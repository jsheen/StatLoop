# StatLoop

**Stat in the Loop**: an agentic workflow for AI-assisted statistical review of clinical trial
protocols and SAPs. The LLM plans and explains, validated statistics computes, a policy gate
checks every action, and the statistician signs off.

![Stat in the Loop overview: where it is used, what it does, and how it is checked](docs/statloop_overview.png)

<sub>Source: `docs/src/overview.html`. Re-render with headless Chrome at 1600×880, scale factor 2.</sub>

The worked use case is **Phase 3 trials in type 2 diabetes**, where a new incretin is compared
with semaglutide 1 mg on HbA1c, body weight and CGM time in range. The workflow covers four steps:

1. **Review.** It checks a protocol and SAP for seeded defects, and a benchmark scores the result.
2. **Priors.** It builds a data-driven prior with a Bayesian network meta-analysis of published
   incretin trials.
3. **Design.** It simulates non-inferiority-then-superiority designs under both ICH E9(R1)
   estimands and reports assurance.
4. **CGM.** It adds time in range as a key secondary endpoint, including the effect of a CGM substudy.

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
| `ni_sample_size` | Per-arm n for non-inferiority or superiority of means, with dropout inflation, checked against a stated n | EXACT |
| `nma` | Bayesian random-effects NMA of an evidence file. The posterior is a mixture over a τ grid, so no MCMC. Returns the predictive effect in a new trial, heterogeneity warnings, and direct vs indirect evidence | EXACT (quadrature) |
| `design_assurance` | Simulates a two-arm T2D trial under the efficacy and treatment-regimen estimands, with discontinuation, rescue and missing data. Reports power or assurance for a fixed testing sequence, plus type I error at the margin | ESTIMATED (Monte Carlo SE) |
| `graph_check` | Checks the structure of a graphical multiplicity procedure (Bretz et al. 2009), plus simulated worst-case FWER | EXACT / ESTIMATED |
| `list_documents`, `read_document` | Read the documents under review (`.md`, `.txt`, `.json` for now) | — |
| `submit_finding` | Record a finding for the statistician | — |

## Policy rules (`python/statloop/gate/policy.py`)

1. **Registry only.** Unknown tools are blocked.
2. **Valid arguments.** Each call must match the tool's schema exactly; extra fields are refused.
3. **Documents confined.** Reads cannot leave `data/docs`, which is also mounted read-only.
4. **Findings need evidence.** A finding needs a citation and the run IDs of successful checks from the same session.
5. **Null scenario first.** A power finding is refused until a null-scenario check has run
   (`exact_type1_error`, or `design_assurance`, which always simulates at the margin).
6. **Estimands are not pooled silently.** An NMA that mixes efficacy and treatment-regimen
   estimates is refused unless the call sets `allow_mixed_estimands` and gives a rationale.
7. **Priors need provenance.** An assurance prior must come from an `nma` run in the same
   session. The gate copies the predictive mean and SD from that run, so the agent never types a
   prior. The gate also loads evidence files itself and returns their hash with the result.


Every call is logged: run ID, session, tool, argument hash, decision, result hash, image tag, model,
and prompt hash. Document text never goes in the log.

## Type 2 diabetes use case

### Evidence (`data/docs/evidence/incretin_hba1c.json`)

The file holds 25 HbA1c treatment differences from nine trials:
- SUSTAIN 1, 4, 5 and 7
- SURPASS-1, -2, -4, -5 and J-mono

Each row records its estimand, duration, background therapy, CI level (some are multiplicity-adjusted
97.5% CIs), source, and the place in the paper the number came from. Every number was checked
against the paper's text or abstract. `estimand_basis` records how each trial's estimand was confirmed.

SURPASS-2 reports the treatment-regimen estimand, and SURPASS-5 reports both estimands. The other
trials report efficacy (on treatment, without rescue). Rule 6 makes the choice explicit. When
estimands are mixed, each study contributes one estimand (the first one listed), and the R code
refuses a study that reports the same comparison twice.

| Network | Tirzepatide 15 mg vs semaglutide 1 mg |
|---|---|
| Efficacy estimand (8 trials) | −0.37 (posterior SD 0.15, τ ≈ 0.15) |
| Treatment-regimen where available, with a rationale | −0.40; direct −0.45 and indirect −0.45 agree |

### Quantitative benchmarks (no LLM)

`cd stats && Rscript ../benchmark/quantitative/run.R` (about 2 minutes) writes
`benchmark/results/quantitative.md`. All results come from the validated tools, with a fixed seed.

**1. Does the prior predict trials it hasn't seen?** Each trial is left out in turn, and its 18
contrasts are predicted from the rest:
- Mean log predictive score: −0.59 (NMA), −1.38 (fixed effect, no heterogeneity), −1.93 (vague prior)
- Coverage of 95% predictive intervals: 89%
- The misses are SURPASS-5, which added tirzepatide to titrated insulin. Its placebo arm improved
  as well, so the placebo-adjusted effects are smaller. That is a transitivity violation the
  validation found by itself.

**1b. Do effect modifiers help?** Meta-regression on background insulin, and separately on
baseline HbA1c, lowers the log score in the same test (−0.76 and −0.85 vs −0.59), so both are
rejected. SURPASS-5 is set apart by insulin titrated to target in both arms, a feature no other
trial shares. Dropping it moves the prior from N(−0.37, 0.22²) to N(−0.49, 0.16²), and the
probability of success at 400 per arm from 69% to 83%. The report flags this for the statistician
to decide; the primary analysis keeps all trials.

**2. How likely is each design to succeed?** A new incretin is compared with semaglutide 1 mg,
under the NMA-based robust prior. Success means NI and then superiority on HbA1c, under the
treatment-regimen estimand:

| Design | n per arm | Claimed | Probability of success |
|---|---|---|---|
| A. Sized for non-inferiority | 354 | 90% power (NI) | 65% |
| B. Sized for superiority at the prior's point estimate | 231 | 90% power | **55%** |
| Evidence-based (90% of the achievable plateau) | 400 | — | 69% |
| C. Sized for superiority at a conservative −0.2 | 795 | 90% power | 75% |

- Type I error at the margin is checked at every n, for both estimands. A precise check gives 0.023 / 0.027 (SE 0.0016).
- Against C, the evidence-based design uses **50% fewer patients for 6 points less** probability of success.
- B's claimed 90% is really 55%.
- The ordering holds when discontinuation is doubled, with SD 1.3, when no effect is kept after stopping, and with a less favourable prior.

### Longitudinal design (`design_longitudinal`)

A visit-level simulation of the trial, analysed the way SURPASS-2 was. Each patient has:
- visits at weeks 0–24 and 40;
- an HbA1c course that follows dose escalation (tirzepatide-like 2.5 → 15 mg; semaglutide 0.25 → 1 mg);
- a discontinuation hazard that is higher during escalation;
- rescue after two visits at or above 9.5%, calibrated to SURPASS-2's 1.3–2.8% rescue rates;
- after stopping, a drift back toward baseline. Some patients who stop leave the study, and the
  rest are retrieved dropouts.

The analyses are MMRM for the efficacy estimand, and ANCOVA with multiple imputation from
retrieved dropouts for the treatment-regimen estimand, with jump-to-reference as a sensitivity.
The MMRM uses a closed-form fit for monotone missing data, about 3 ms per trial, so a run takes
seconds. Every parameter carries a label (VERIFIED, DERIVED, CALIBRATED or ASSUMED) and its source.

`cd stats && Rscript ../benchmark/quantitative/longitudinal.R` (80 s, parallel) writes
`benchmark/results/longitudinal.md`. At 400 per arm under the NMA prior:
- **The two simulators agree.** The longitudinal model gives 76% / 70% probability of success
  (efficacy / treatment-regimen). The endpoint-only `design_assurance` gives 75% / 69%.
- **Type I error is controlled at each estimand's margin.** The MMRM gives 0.022. Multiple
  imputation gives 0.021 in a 4,000-trial check.
- **The total amount of discontinuation matters; its timing barely does.** Making early
  discontinuation 6× more likely during escalation costs at most 1 point. Raising the new arm's
  discontinuation from 12% to 20% cuts treatment-regimen assurance from 70% to 51%.
- **Jump-to-reference is not conservative against an active comparator.** "Reference" means staying
  on semaglutide, which is better than what happens after stopping. So imputing from retrieved
  dropouts is the stricter analysis here.
- **A week-24 primary time point costs nothing** under these assumptions (75% / 71% vs 76% / 70%).
  That would shorten the trial by 16 weeks.

### Site selection: where to recruit (`site_selection`)

Phase 3 trials more often run late than fail on the endpoint, and much of the delay comes from
recruitment. `site_selection` chooses trial sites using public data:
- **Counties:** CDC PLACES diagnosed-diabetes prevalence and adult population, 2,956 counties.
- **Candidate sites:** US facilities from 238 Phase 3 type 2 diabetes trials since 2015, from
  ClinicalTrials.gov. The 847 that ran three or more trials are the candidates.

`python3 data/build_sites.py` rebuilds both files and records the retrieval date.

It balances two objectives:
1. **Enrolment.** Each county's diabetic adults are shared among nearby sites (a Huff model with
   an outside option), and sites recruiting for other trials compete for the same patients. Two
   sites in one city split one pool.
2. **Representativeness (information).** Site-level effects vary and are spatially correlated
   (a Gaussian process). The error between the trial's site-weighted effect and the
   population-average effect grows when sites cluster. **Effective n** converts that error into
   patients.

Greedy optimisation with a swap pass traces the Pareto front. `cd stats && Rscript
../benchmark/quantitative/sites.R` writes `benchmark/results/sites.md`. With 40 sites and 800 patients:

| Design | Patients/month | Months to 800 | Effective n |
|---|---|---|---|
| Enrolment only | 89 | 10.5 | 660 |
| **Optimised, weight 0.25** | **81** | **11.4** | **750** |
| Baseline: most experienced sites | 39 | 22.3 | 729 |
| Baseline: highest-prevalence counties | 38 | 22.9 | 693 |

- The optimised design is about twice as fast as choosing the most experienced sites **and** more
  representative. That holds in all eight robustness scenarios (competition, catchment, effect
  range and SD).
- Targeting high-prevalence counties alone is worst on both counts.
- Enrolment rates are relative. No site-level enrolment data are public, so a sponsor would
  calibrate them with its own records.

![Selected sites](benchmark/results/sites_map.png)

### Seeded-defect benchmark

The benchmark checks whether the agent finds statistical errors in a trial's **protocol and SAP**,
the documents that fix the design and analysis before any data exist. Each case is a synthetic
document set for a hypothetical drug with errors planted on purpose, plus an answer key.

| Case | Design | Seeded defects |
|---|---|---|
| `t2d-ni-301` | T2D, Drug Y vs semaglutide 1 mg, non-inferiority | 5: missing dropout inflation (300 vs 354 per arm); estimand mismatch between protocol and SAP; weight and TIR each at full α (FWER ≈ 0.049); 0.4 vs 0.3 margin; TIR "powered" in all patients but measured in a 30% CGM substudy (≈60%) |
| `t2d-pbo-302` | T2D on basal insulin, 3 doses vs placebo | 5: SD 0.8 in the SAP vs 1.1 in the protocol (82 vs 154 per arm); three tests at 0.0125 (weights sum to 1.5); hypothetical estimand analysed as treatment policy; completer set instead of mITT; hypoglycaemia Poisson model without exposure offset |
| `obesity-bin-303` | Obesity, binary ≥5% responder vs placebo | 4: 170 per arm is 80% power, not 90% (227); interim at full α with no spending (overall α ≈ 0.042); complete-case analysis vs the composite strategy; response as 5 kg instead of 5% |
| `t2d-ni-clean-304` | Corrected version of `t2d-ni-301` | 0: every finding is a false positive |

Each key also lists correct items that look suspicious, to test for false alarms. One example is
the pooled z-test's maximum exact α of 0.027 at 227 per arm, which is conventional. R tests
(`stats/tests/testthat/test-benchmark-truths.R`) recompute every number an answer key states.

The gate mounts only the case's `docs/` folder. The agent cannot see the other cases (for
example, the clean twin of a flawed SAP) or the answer key next to it.

Run every case and score it. This calls the Claude API:

```sh
cd python && uv run python -m statloop.bench.run          # or: ... run t2d-pbo-302
```

It prints the defects found and the false positives for each case, and writes
`benchmark/results/<timestamp>.json` with the scores and memos. To review one case by hand:

```sh
export STATLOOP_DOCS_DIR=./benchmark/cases/t2d-ni-301/docs
docker compose up -d --wait --force-recreate gate
docker compose run --rm agent statloop.agent.main "Review the protocol synopsis and SAP."
cd python && uv run python -m statloop.bench.score ../audit/audit.jsonl ../benchmark/cases/t2d-ni-301/key.json
```

Scoring matches each finding to at most one defect: the categories must match, and at least one
of the defect's keywords must appear. This keyword matching is cheap and reproducible but crude,
so read the memos as well.

### Design memo

```sh
docker compose run --rm agent statloop.agent.main "Write a design memo for a 40-week phase 3 trial \
of a new once-weekly dual incretin versus semaglutide 1 mg on metformin. Build the prior from \
evidence/incretin_hba1c.json using tirzepatide 15 mg as the analogue, compare 300, 354 and 450 per \
arm, and report assurance under both estimands with and without a CGM substudy."
```

The design tool's model parameters (discontinuation, rescue, the effect kept after stopping,
SDs, correlations, TIR effect) are **assumptions** with defaults loosely based on SURPASS-2 and
SUSTAIN 7. Every result echoes them, so the memo can state them.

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

CI (`.github/workflows/ci.yml`) runs on every push and pull request. It runs the R tests, then
the Python tests, then builds both images and runs the end-to-end smoke test. CI makes no Claude
API calls.

```sh
cd stats && Rscript -e 'source("R/tools.R"); testthat::test_dir("tests/testthat")'
cd python && STATLOOP_GATE_AUTOSTART=0 uv run --extra agent pytest
```

The T2D tests check the tools against closed forms (textbook NI formula, Bucher indirect
comparison, inverse-variance pooling, shared-arm covariance) and published designs. The NI formula
gives 464 per arm for SURPASS-2's stated assumptions, against the 468 the paper implies. The tests
also check that the simulation matches the analytic power when there are no intercurrent events,
and that an invalid graph shows its 1 − 0.975² FWER.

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
- More seeded-defect documents (and real public SAPs) for the benchmark
- Weight and TIR evidence files; per-endpoint priors
- Pharmaverse base image to match Roche's stack (`ghcr.io/pharmaverse/docker_pharmaverse`; amd64 only, several GB)

Synthetic and public data only. Planned benefits are design goals, not demonstrated results.

