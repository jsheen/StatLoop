# StatLoop

**Stat in the Loop**: an agentic workflow for AI-assisted statistical work on Phase 3 trial
design. The LLM plans and explains, validated R code computes every number, a policy gate checks
every action, and the statistician frames the question and signs off.

![Stat in the Loop overview: where it is used, what it does, and how it is checked](docs/statloop_overview.png)

<sub>Source: `docs/src/overview.html`. Re-render with headless Chrome at 1600×1170, scale factor 2.</sub>

The worked use case is the **end-of-Phase-2 decision for a type 2 diabetes drug**: a new
incretin (a GLP-1-based drug, like semaglutide or tirzepatide) compared with semaglutide 1 mg.

**A real counterpart.** Roche's enicepatide (CT-388), a once-weekly dual GLP-1/GIP agonist from
the Carmot acquisition, is at this stage. In its Phase 2 trial in type 2 diabetes, HbA1c fell by
2.65 percentage points at 48 weeks on the 24 mg dose, and by 4.13 points in patients starting
above 8.5% ([Roche, September 2026](https://www.biospace.com/press-releases/ad-hoc-announcement-pursuant-to-art-53-lr-roche-announces-positive-phase-ii-results-for-dual-glp-1-gip-receptor-agonist-enicepatide-in-people-living-with-type-2-diabetes-and-overweight-or-obesity)).
Phase 3 trials (Enith1 and Enith2) were announced for 2026. StatLoop's drug stays hypothetical: it
uses only published SUSTAIN and SURPASS trials, with tirzepatide, also a dual GLP-1/GIP agonist,
as the analogue for the prior. No Roche data are used.

**What is measured.**
- **HbA1c (primary endpoint).** Glycated haemoglobin: the percentage of haemoglobin with
  glucose attached. Red blood cells live about three months, so HbA1c reflects average blood
  glucose over the previous two to three months. It is the established surrogate biomarker for
  glycaemic control and the standard primary endpoint for diabetes drug approval. Lower is
  better: trials like SURPASS-2 start near 8.3% and reach about 6.4% after 40 weeks. The effect
  is the difference in change from baseline between arms, in percentage points.
- **Body weight (key secondary).** Change from baseline in kg; incretins lower weight as well as
  glucose.
- **CGM time in range (key secondary).** The percentage of time a continuous glucose monitor
  reads 70–180 mg/dL. It captures day-to-day glucose swings that HbA1c averages out; consensus
  targets are above 70%. Only patients wearing a monitor contribute, which matters when CGM is a
  substudy.

## What has been done

| Area | Headline result | Details |
|---|---|---|
| **Architecture** | Agent, gate and stats run in isolated containers; 10 registry tools; 7 policy rules (for example, a prior must come from a logged evidence synthesis, and estimands are never pooled silently); every call is audited | [Architecture, tools and rules](docs/architecture.md) |
| **Evidence and priors** | 25 verified HbA1c contrasts from 9 SUSTAIN and SURPASS trials. Predicting each trial from the others, the NMA scores −0.59 (log predictive) vs −1.93 for a vague prior, with 89% coverage; the one miss (SURPASS-5) is a real transitivity problem, and two plausible effect modifiers were rejected because they made predictions worse | [Evidence and priors](docs/evidence-and-priors.md) |
| **Design efficiency** | A design sized for 90% power on the prior's point estimate really has a 60% chance of success. The evidence-based design uses 50% fewer patients than a conservatively sized one for 6 points less probability of success, with type I error checked at every n. A closed form shows each prior's ceiling on probability of success and which upstream inputs move the sample size most | [Design efficiency](docs/design-efficiency.md) |
| **Longitudinal design** | Visit-level simulation analysed as SURPASS-2 was (MMRM, multiple imputation, jump-to-reference). It agrees with the simpler model (76% / 70% vs 75% / 69%), controls type I error, and shows that how much patients discontinue matters while when they do barely does, and that jump-to-reference is not the conservative analysis against an active comparator | [Longitudinal design](docs/longitudinal.md) |
| **Site selection** | From public CDC and ClinicalTrials.gov data, sites chosen to balance enrolment and representativeness enrol about twice as fast as the most experienced sites (11 vs 22 months to 800 patients) and are more representative (effective n 750 vs 729) | [Site selection](docs/site-selection.md) |
| **Review agent** | Seeded-defect benchmark: 3 flawed protocol/SAP sets with 14 defects and 1 clean set to catch false alarms. Ready, not yet run (it calls the Claude API) | [Review benchmark](docs/review-benchmark.md) |
| **Optional: PK/PD (ODE) model** | A mechanistic drug → glucose → HbA1c model checks the design assumptions: the assumed time constants were off by 1.5–2.5 weeks but do not change the probability of success; escalation changes the speed, not the week-40 effect | [PK/PD module](docs/pkpd-optional.md) |
| **Testing** | 168 R tests against closed forms and published designs (for example, SURPASS-2's sizing reproduced: 464 vs 468 per arm), 23 Python tests, 16 end-to-end checks through the gate; all run in CI | [Development and tests](docs/development.md) |

Everything above except the review agent runs without an LLM or API key, from a fixed seed.
Productivity gains for statisticians have not been measured yet.

For context, [AI and ML in clinical development](docs/ai-in-clinical-development.md) maps the
emerging areas, the precedents at Genentech and Roche, and where StatLoop fits. [Agentic workflows compared](docs/agentic-workflows-comparison.md) sets
StatLoop against published agentic trial-design systems, including where it is weaker.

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

## Roadmap

For heterogeneous effects (subgroups) and drug interactions, see [Future avenues](docs/future-avenues.md). For causal inference and AI more broadly (automated trial emulation, data fusion, sensitivity analysis, transportability), see [Causal inference avenues](docs/causal-inference-avenues.md).

- Protocol digitization into a structured study definition, with a citation for every field
- Cross-document QC with Z3
- Dafny-verified multiplicity-graph checker
- PDF input
- Reviewer sign-off app (teal)
- More seeded-defect documents (and real public SAPs) for the benchmark
- Weight and TIR evidence files; per-endpoint priors
- Pharmaverse base image to match Roche's stack (`ghcr.io/pharmaverse/docker_pharmaverse`; amd64 only, several GB)

Synthetic and public data only. Planned benefits are design goals, not demonstrated results.
