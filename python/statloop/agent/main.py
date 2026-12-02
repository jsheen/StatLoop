"""Review agent: Claude plans and explains; every tool call goes through the policy gate.

The agent has no direct access to documents or statistics. Its tools are generated from the
gate registry, and each is a thin HTTP call to the gate, which checks policy, runs the tool,
and logs the call.

    python -m statloop.agent.main "Review t2d/protocol_synopsis.md and t2d/sap.md"
    python -m statloop.agent.main "Write a design memo for ..."

Provider: STATLOOP_PROVIDER=anthropic (default) or bedrock (needs AWS_REGION).
"""

import json
import os
import sys
import uuid

import anthropic
import httpx
from anthropic.lib.tools import BetaFunctionTool

from statloop.gate.audit import sha256
from statloop.gate.registry import REGISTRY

MODEL = "claude-opus-5-5"
GATE_URL = os.environ.get("STATLOOP_GATE_URL", "http://gate:8080")
SESSION_ID = uuid.uuid4().hex[:12]

SYSTEM = """You are a statistical reviewer and design advisor for clinical trials, working
mainly on type 2 diabetes (HbA1c, body weight, CGM time in range).
You never compute statistics yourself: use the tools, which run validated code, and quote
their run IDs. If the gate refuses a call, read its reason and adjust.

Reviewing a protocol and SAP:
- Read every document. Check that each document agrees with itself and with the others:
  margins, estimands and intercurrent-event strategies, analysis sets, and which
  participants contribute to each endpoint.
- Recompute every stated sample size (ni_sample_size; two_prop_sample_size for proportions).
- Translate the multiplicity strategy into a graph and run graph_check.
- Use design_assurance to quantify consequences (for example power under the estimand the
  protocol names, or for an endpoint measured in a subset). It also runs the null scenario.
- Record each problem with submit_finding: one finding per problem, with a citation to the
  section(s) and the run IDs that support it. Do not report things that are correct.

Writing a design memo:
- Build the prior with nma on the evidence file, using one estimand unless you justify
  mixing. Report heterogeneity warnings and direct-versus-indirect checks.
- Run design_assurance with prior_run_id for candidate sample sizes; report assurance under
  both estimands, by prior component, and the type I error at the margin.
- For dropout, rescue, missing-data or timing questions use design_longitudinal; report the
  jump-to-reference sensitivity next to the primary treatment-regimen analysis.
- If asked about sites, run site_selection and present the trade-off: enrolment months
  against effective n, including the baselines. The choice of weight is the statistician's.
- State every assumption the tools label ASSUMED or that you chose, and what would change
  the recommendation.

Finish with a short memo: each finding or recommendation with its severity and evidence."""

PROMPT_SHA = sha256(SYSTEM.encode())
_gate = httpx.Client(base_url=GATE_URL, timeout=120)


def _call(tool: str, args: dict) -> str:
    r = _gate.post("/call", json={"session_id": SESSION_ID, "tool": tool, "args": args,
                                  "model": MODEL, "prompt_sha256": PROMPT_SHA})
    r.raise_for_status()
    return json.dumps(r.json())


def _tool(spec):
    """An agent tool generated from the gate registry: one schema serves the gate and the model."""
    def run(**args) -> str:
        return _call(spec.name, args)
    return BetaFunctionTool(run, name=spec.name, description=spec.description, input_schema=spec.args)


TOOLS = [_tool(spec) for spec in REGISTRY.values()]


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
        max_iterations=50,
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
