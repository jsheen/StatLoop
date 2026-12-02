# StatLoop

**Stat in the Loop**: an agentic workflow for AI-assisted statistical review of clinical trial
protocols and SAPs. The LLM plans and explains, validated statistics computes, a policy gate
checks every action, and the statistician signs off.

This repository is the first slice of layer 1 of the design (protocol and SAP review). It has two
statistics tools, the policy gate, the review agent and a synthetic demo SAP.

## Architecture

```
            egress (Claude API / Bedrock)
                 │
 ┌───────┐  agentnet   ┌──────┐  toolnet   ┌───────┐
 │ agent │ ──────────► │ gate │ ─────────► │ stats │
 └───────┘  (internal) └──────┘ (internal) └───────┘
  Claude                 │  policy rules     R: validated
  Tool Runner            │  audit log        statistics
                         ▼
               data/docs (read-only)
```

| Service | Image | Role |
|---|---|---|
| `stats` | `rocker/r-ver:4.5.2`, pinned by digest | Registry tools behind a plumber API. Unit tests run during the image build. No network access. |
| `gate` | `python:3.12-slim` | The agent's only route to tools and documents. It checks each call against the policy rules, runs it or refuses with a reason, and writes `audit/audit.jsonl`. No internet. |
| `agent` | same Python image | Claude (`claude-opus-5-5`) via the Anthropic SDK Tool Runner. Every tool is an HTTP call to the gate. It can reach `gate` and the Claude API, but not `stats` or the documents. |

The Docker networks enforce the isolation, so it holds even if the agent's code misbehaves.

## Tools

| Tool | What it does | Label |
|---|---|---|
| `two_prop_sample_size` | Per-arm n for two proportions (one-sided pooled z-test) | EXACT |
| `exact_type1_error` | Type I error by enumerating every outcome: at a given p and the maximum over p | EXACT |
| `list_documents`, `read_document` | Read the documents under review (`.md`, `.txt`, `.json` for now) | — |
| `submit_finding` | Record a finding for the statistician | — |

## Policy rules (`python/statloop/gate/policy.py`)

1. **Registry only.** Unknown tools are blocked.
2. **Valid arguments.** Each call must match the tool's schema exactly; extra fields are refused.
3. **Documents confined.** Reads cannot leave `data/docs`, which is also mounted read-only.
4. **Findings need evidence.** A finding needs a citation and the run IDs of successful checks from the same session.
5. **Null scenario first.** A power finding is refused until a type I error check has run.
# Statistician in the loop. An agentic workflow for clinical trial innovation.

Every call is logged: run ID, session, tool, argument hash, decision, result hash, image tag, model,
and prompt hash. Document text never goes in the log.

## Quick start

Requires Docker. The images total about 1.6 GB.

```sh
docker compose up -d --wait                            # build and start stats + gate
docker compose run --rm agent statloop.agent.smoke     # end-to-end check, no LLM
```

Run the review agent on the demo SAP. This calls the Claude API, which costs money.

```sh
export ANTHROPIC_API_KEY=...
docker compose run --rm agent statloop.agent.main "Review demo_sap.md"
```

To use Amazon Bedrock instead, set `STATLOOP_PROVIDER=bedrock` and `AWS_REGION`, plus AWS credentials.

Stop with `docker compose down`. Images stay cached; `docker system prune` reclaims the space.

## Development

```sh
cd stats && Rscript -e 'source("R/tools.R"); testthat::test_dir("tests/testthat")'
cd python && STATLOOP_GATE_AUTOSTART=0 uv run --extra agent pytest
```

Reference values from the brief are checked in the tests: n = 162.3 per arm for
p0 = 0.30, p1 = 0.45, one-sided α = 0.025 and 80% power, and an exact α of 0.0249 at p = 0.30
with 163 per arm. The maximum α over all null rates is 0.0262 at p = 0.5, above the nominal
0.025, and `exact_type1_error` reports this (`controls_alpha: false`).

## Roadmap

- Protocol digitization into a structured study definition, with a citation for every field
- Cross-document QC with Z3
- Dafny-verified multiplicity-graph checker
- PDF input
- Reviewer sign-off app (teal)
- Seeded-defect benchmark
- Pharmaverse base image to match Roche's stack (`ghcr.io/pharmaverse/docker_pharmaverse`; amd64 only, several GB)

Synthetic and public data only. Planned benefits are design goals, not demonstrated results.

