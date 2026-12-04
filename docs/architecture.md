# Architecture, tools and policy rules

[← Back to README](../README.md)

![StatLoop container architecture](statloop_architecture.png)

<sub>Source: `docs/src/architecture.html`. Re-render with headless Chrome at 1600×900, scale factor 2.</sub>

| Service | Image | Role |
|---|---|---|
| `stats` | `rocker/r-ver:4.5.2`, pinned by digest | Registry tools behind a plumber API (`stats/serve.R`). Unit tests run during the image build. No network access. |
| `gate` | `python:3.12-slim` | The agent's only route to tools and documents. It checks each call against the policy rules, runs it or refuses with a reason, and writes `audit/audit.jsonl`. No internet. |
| `agent` | same Python image | Claude (`claude-opus-5-5`) via the Anthropic SDK Tool Runner. Its tools are generated from the gate registry, and each is an HTTP call to the gate. It can reach `gate` and the Claude API, but not `stats` or the documents. |

The Docker networks enforce the isolation, so it holds even if the agent's code misbehaves.

## Tools

The registry (`python/statloop/gate/registry.py`) is the single definition of every tool: the
gate validates calls against it, and the agent's tool list is generated from it. The R code is
in `stats/R/`, one module per topic.

| Tool | What it does | Label |
|---|---|---|
| `two_prop_sample_size` | Per-arm n for two proportions (one-sided pooled z-test) | EXACT |
| `exact_type1_error` | Type I error by enumerating every outcome: at a given p and the maximum over p | EXACT |
| `ni_sample_size` | Per-arm n for non-inferiority or superiority of means, with dropout inflation, checked against a stated n | EXACT |
| `nma` | Bayesian random-effects NMA of an evidence file, optionally with a trial-level covariate. The posterior is a mixture over a τ grid, so no MCMC. Returns the predictive effect in a new trial, heterogeneity warnings, and direct vs indirect evidence | EXACT (quadrature) |
| `design_assurance` | Endpoint-level simulation of a two-arm T2D trial (HbA1c, weight, CGM time in range) under the efficacy and treatment-regimen estimands. Reports power or assurance for a fixed testing sequence, plus type I error at the margin | ESTIMATED (Monte Carlo SE) |
| `design_longitudinal` | Visit-level simulation with dose escalation, time-dependent discontinuation, rescue and retrieved dropouts; MMRM, multiple imputation and jump-to-reference; type I error per estimand | ESTIMATED |
| `graph_check` | Checks the structure of a graphical multiplicity procedure (Bretz et al. 2009), plus simulated worst-case FWER | EXACT / ESTIMATED |
| `site_selection` | Chooses trial sites trading enrolment speed against representativeness, from public county and site data | ESTIMATED |
| `list_documents`, `read_document` | Read the documents under review (`.md`, `.txt`, `.json` for now) | — |
| `submit_finding` | Record a finding for the statistician | — |

## Phased workflow with sign-off

`statloop.agent.graph` runs the same agent as a [LangGraph](https://langchain-ai.github.io/langgraph/)
graph in phases, and stops after a phase (an interrupt) until the statistician approves it, sends
it back with a note (the phase reruns with the note), or stops the run.

| Workflow | Phases |
|---|---|
| `memo` | prior (`nma`) → sign-off → design (assurance, longitudinal, sites) → sign-off → memo |
| `review` | checks → sign-off → findings (`submit_finding`) → memo |

The graph only orders the work and gives each phase a subset of the tools; a tool outside its
phase is refused before it reaches the gate. All phases use one gate session, so the policy rules
apply as before, and the gate does not rely on the graph. Sign-offs are kept in the graph's state
and printed at the end. They are not in `audit.jsonl` yet, and the gate does not require them:
a gate-enforced sign-off needs a channel the agent cannot reach. `--mermaid` prints the graph.

## Policy rules (`python/statloop/gate/policy.py`)

1. **Registry only.** Unknown tools are blocked.
2. **Valid arguments.** Each call must match the tool's schema exactly; extra fields are refused.
3. **Documents confined.** Documents and datasets (evidence files, site files) are read only
   from `data/docs`, which is also mounted read-only. Datasets must be JSON.
4. **Findings need evidence.** A finding needs a citation and the run IDs of successful checks
   from the same session.
5. **Null scenario first.** A power finding is refused until a null-scenario check has run
   (`exact_type1_error`, or `design_assurance` / `design_longitudinal`, which always simulate at
   the margin).
6. **Estimands are not pooled silently.** An NMA that mixes efficacy and treatment-regimen
   estimates is refused unless the call sets `allow_mixed_estimands` and gives a rationale.
7. **Priors need provenance.** An assurance prior must come from an `nma` run in the same
   session. The gate copies the predictive mean and SD from that run, so the agent never types a
   prior. The gate also loads datasets itself and returns their hashes with the result.

Every call is logged: run ID, session, tool, argument hash, decision, result hash, image tag,
model, and prompt hash. Document text never goes in the log.
