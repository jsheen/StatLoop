"""Review agent: Claude plans and explains; every tool call goes through the policy gate.

The agent has no direct access to documents or statistics. Each tool below is a thin
HTTP call to the gate, which checks policy, runs the tool, and logs the call.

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
from anthropic import beta_tool

from statloop.gate.audit import sha256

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
def ni_sample_size(margin: float, sd: float, true_diff: float = 0.0, alpha: float = 0.025,
                   power: float = 0.9, dropout: float = 0.0, ratio: float = 1.0,
                   stated_n_per_arm: int | None = None) -> str:
    """Per-arm sample size for non-inferiority (or superiority with margin 0) of means, where
    lower is better (e.g. HbA1c). Returns evaluable and randomized n and, if a stated n is
    given, whether it is sufficient.

    Args:
        margin: Non-inferiority margin in outcome units (0 for superiority).
        sd: Standard deviation of the outcome.
        true_diff: Assumed true difference, new minus control.
        alpha: One-sided significance level.
        power: Target power.
        dropout: Fraction of participants without an evaluable outcome.
        ratio: Allocation ratio new:control.
        stated_n_per_arm: Randomized n per arm stated in the document.
    """
    args = {"margin": margin, "sd": sd, "true_diff": true_diff, "alpha": alpha, "power": power,
            "dropout": dropout, "ratio": ratio}
    return _call("ni_sample_size", args | ({"stated_n_per_arm": stated_n_per_arm} if stated_n_per_arm else {}))


@beta_tool
def nma(dataset: str, estimands: list[str], reference: str, target: list[str],
        tau_prior_sd: float = 0.2, allow_mixed_estimands: bool = False,
        mixing_rationale: str | None = None) -> str:
    """Bayesian network meta-analysis of an evidence file. Returns the posterior of the target
    contrast and its predictive distribution in a new trial (usable as a prior), heterogeneity,
    and a direct-versus-indirect check.

    Args:
        dataset: Evidence JSON file relative to the documents folder.
        estimands: Estimands to include: "efficacy" and/or "treatment_regimen".
        reference: Reference treatment (e.g. "placebo").
        target: [treatment, comparator], e.g. ["tirzepatide_15mg", "semaglutide_1mg"].
        tau_prior_sd: Half-normal prior SD for between-trial heterogeneity.
        allow_mixed_estimands: Set true only with a mixing_rationale.
        mixing_rationale: Why pooling different estimands is acceptable here.
    """
    args = {"dataset": dataset, "estimands": estimands, "reference": reference, "target": target,
            "tau_prior_sd": tau_prior_sd, "allow_mixed_estimands": allow_mixed_estimands}
    return _call("nma", args | ({"mixing_rationale": mixing_rationale} if mixing_rationale else {}))


@beta_tool
def design_assurance(n_per_arm: int, margin: float = 0.3, alpha: float = 0.025,
                     true_effect: float | None = None, prior_run_id: str | None = None,
                     prior_weight: float = 0.8, hierarchy: list[str] | None = None,
                     assumptions: dict | None = None, n_sim: int = 2000) -> str:
    """Simulate a two-arm T2D trial (new vs active control) under the efficacy and
    treatment-regimen estimands. Give true_effect for power, or prior_run_id (an nma run) for
    assurance. Always reports type I error at the non-inferiority boundary.

    Args:
        n_per_arm: Randomized participants per arm.
        margin: HbA1c non-inferiority margin (percentage points).
        alpha: One-sided alpha.
        true_effect: Efficacy-estimand HbA1c difference, new minus control.
        prior_run_id: run_id of an nma call whose predictive distribution is the prior.
        prior_weight: Weight on the informative prior; the rest is a vague N(0, 1) component.
        hierarchy: Fixed testing sequence from hba1c_ni, hba1c_sup, weight_sup, tir_sup.
        assumptions: Optional overrides: sd_hba1c, hba1c_control, p_disc [control, new],
            p_rescue [control, new], p_missing_given_disc, retain, rescue_hba1c, weight_control,
            weight_effect, sd_weight, tir_control, tir_effect, sd_tir, rescue_tir,
            cgm_fraction, rho_hba1c_weight, rho_hba1c_tir.
        n_sim: Number of simulated trials.
    """
    args = {"n_per_arm": n_per_arm, "margin": margin, "alpha": alpha, "prior_weight": prior_weight,
            "n_sim": n_sim} | (assumptions or {})
    if true_effect is not None:
        args["true_effect"] = true_effect
    if prior_run_id is not None:
        args["prior_run_id"] = prior_run_id
    if hierarchy:
        args["hierarchy"] = hierarchy
    return _call("design_assurance", args)


@beta_tool
def graph_check(hypotheses: list[str], weights: list[float], transitions: list[list[float]],
                alpha: float = 0.025) -> str:
    """Check a graphical multiple-testing procedure (Bretz et al. 2009): whether its structure
    guarantees FWER control, and its simulated worst-case FWER.

    Args:
        hypotheses: Hypothesis names, in order.
        weights: Initial share of alpha for each hypothesis.
        transitions: k x k matrix; row i gives how hypothesis i's alpha passes on when rejected.
        alpha: One-sided familywise alpha.
    """
    return _call("graph_check", {"hypotheses": hypotheses, "weights": weights,
                                 "transitions": transitions, "alpha": alpha})


@beta_tool
def site_selection(n_sites: int = 40, target_n: int = 800, weights: list[float] = [0, 0.25, 0.5, 1],
                   min_trials: int = 3) -> str:
    """Choose US trial sites for a T2D trial, trading enrolment speed (patients near the site,
    shared with nearby sites and competing trials) against representativeness of the diabetic
    population (spatially correlated site effects). Uses the public county and site files.

    Args:
        n_sites: Number of sites to select.
        target_n: Total patients to randomise.
        weights: Weights on representativeness to trace the trade-off (0 = enrolment only).
        min_trials: Candidate sites must have run at least this many T2D Phase 3 trials.
    """
    return _call("site_selection", {"n_sites": n_sites, "target_n": target_n, "weights": weights,
                                    "min_trials": min_trials})


@beta_tool
def submit_finding(severity: str, category: str, claim: str, citation: str,
                   check_run_ids: list[str]) -> str:
    """Record one review finding for the statistician.

    Args:
        severity: One of critical, major, minor.
        category: One of consistency, power, multiplicity, estimand, evidence, causal, other.
        claim: What is wrong, in one or two sentences.
        citation: Document, page and sentence the finding rests on.
        check_run_ids: run_id values of the tool calls that support the finding.
    """
    return _call("submit_finding", {"severity": severity, "category": category, "claim": claim,
                                    "citation": citation, "check_run_ids": check_run_ids})


TOOLS = [list_documents, read_document, two_prop_sample_size, exact_type1_error, ni_sample_size,
         nma, design_assurance, graph_check, site_selection, submit_finding]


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
