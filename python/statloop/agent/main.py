"""Review agent: Claude plans and explains; every tool call goes through the policy gate.

The agent has no direct access to documents or statistics. Each tool below is a thin
HTTP call to the gate, which checks policy, runs the tool, and logs the call.

    python -m statloop.agent.main "Review the SAP in sap.md"

Provider: STATLOOP_PROVIDER=anthropic (default) or bedrock (needs AWS_REGION).
"""

import json
import os
import sys
import uuid

import anthropic
import httpx
from anthropic import beta_tool

from statloop.gate.audit import sha256

MODEL = "claude-opus-5-5"
GATE_URL = os.environ.get("STATLOOP_GATE_URL", "http://gate:8080")
SESSION_ID = uuid.uuid4().hex[:12]

SYSTEM = """You are a statistical reviewer of clinical trial protocols and SAPs.
You never compute statistics yourself: use the tools, which run validated code.
Read the documents, recompute stated sample sizes and check type I error, then record
each problem with submit_finding, citing the document passage and the run IDs of the
checks that support it. If the gate refuses a call, read its reason and adjust.
Finish with a short review memo listing each finding with its severity and evidence."""

PROMPT_SHA = sha256(SYSTEM.encode())
_gate = httpx.Client(base_url=GATE_URL, timeout=120)


def _call(tool: str, args: dict) -> str:
    r = _gate.post("/call", json={"session_id": SESSION_ID, "tool": tool, "args": args,
                                  "model": MODEL, "prompt_sha256": PROMPT_SHA})
    r.raise_for_status()
    return json.dumps(r.json())


@beta_tool
def list_documents() -> str:
    """List the protocol and SAP documents available for review."""
    return _call("list_documents", {})


@beta_tool
def read_document(path: str) -> str:
    """Read one document under review.

    Args:
        path: Path relative to the documents folder, as given by list_documents.
    """
    return _call("read_document", {"path": path})


@beta_tool
def two_prop_sample_size(p0: float, p1: float, alpha: float = 0.025, power: float = 0.8) -> str:
    """Recompute the per-arm sample size for a two-proportion comparison
    (one-sided pooled z-test). Returns the exact and rounded-up n and a run_id.

    Args:
        p0: Control response rate, between 0 and 1.
        p1: Treatment response rate, between 0 and 1.
        alpha: One-sided significance level.
        power: Target power.
    """
    return _call("two_prop_sample_size", {"p0": p0, "p1": p1, "alpha": alpha, "power": power})


@beta_tool
def exact_type1_error(n: int, alpha: float = 0.025, p: float | None = None) -> str:
    """Exact type I error of the pooled z-test with n per arm, by enumerating all
    outcomes: the value at p (if given) and the maximum over all null rates.

    Args:
        n: Sample size per arm.
        alpha: One-sided nominal significance level.
        p: Optional common null response rate to evaluate at.
    """
    args = {"n": n, "alpha": alpha} | ({"p": p} if p is not None else {})
    return _call("exact_type1_error", args)


@beta_tool
def submit_finding(severity: str, category: str, claim: str, citation: str,
                   check_run_ids: list[str]) -> str:
    """Record one review finding for the statistician.

    Args:
        severity: One of critical, major, minor.
        category: One of consistency, power, multiplicity, estimand, causal, other.
        claim: What is wrong, in one or two sentences.
        citation: Document, page and sentence the finding rests on.
        check_run_ids: run_id values of the tool calls that support the finding.
    """
    return _call("submit_finding", {"severity": severity, "category": category, "claim": claim,
                                    "citation": citation, "check_run_ids": check_run_ids})


TOOLS = [list_documents, read_document, two_prop_sample_size, exact_type1_error, submit_finding]


def make_client():
    """Return (client, model, extra request kwargs) for the configured provider."""
    if os.environ.get("STATLOOP_PROVIDER", "anthropic") == "bedrock":
        # Bedrock has no server-side fallbacks: use the client-side refusal middleware.
        client = anthropic.AnthropicBedrockMantle(
            aws_region=os.environ["AWS_REGION"],
            middleware=[anthropic.BetaRefusalFallbackMiddleware([{"model": "anthropic.claude-opus-4-8"}])],
        )
        return client, f"anthropic.{MODEL}", {}
    # First-party API: on a policy refusal, the server re-runs the request on a fallback model.
    return anthropic.Anthropic(), MODEL, {"betas": ["server-side-fallback-2026-07-01"],
                                          "fallbacks": "default"}


def main(task: str) -> int:
    client, model, extra = make_client()
    runner = client.beta.messages.tool_runner(
        model=model,
        max_tokens=16000,
        thinking={"type": "adaptive"},
        output_config={"effort": "high"},
        system=SYSTEM,
        tools=TOOLS,
        messages=[{"role": "user", "content": task}],
        max_iterations=30,
        **extra,
    )
    final = runner.until_done()
    if final.stop_reason == "refusal":
        print(f"Request declined: {final.stop_details}", file=sys.stderr)
        return 1
    print(f"session {SESSION_ID}\n")
    print("".join(b.text for b in final.content if b.type == "text"))
    return 0


if __name__ == "__main__":
    sys.exit(main(" ".join(sys.argv[1:]) or "Review the documents under review."))
