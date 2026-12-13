# StatLoop

[![CI](https://github.com/jsheen/StatLoop/actions/workflows/ci.yml/badge.svg)](https://github.com/jsheen/StatLoop/actions/workflows/ci.yml)

**Stat in the Loop**: a reliable agentic workflow for Phase 3 trial design, behind a chat
interface: the LLM plans and explains, validated code computes every number, a policy gate
enforces regulatory rules, and the statistician signs off. The chat, one entry point that runs
each module, is [planned](docs/chat-orchestrator.md); today the workflows run from the command line.

Methods: Bayesian inference (network meta-analysis priors, assurance), decision analysis
(probability of success, trade-offs between enrolment speed and representativeness), simulation
of clinical biomarker endpoints (HbA1c, CGM time in range), public real-world data for site
selection, and mechanistic PK/PD modelling. [GxP and HIPAA](docs/compliance.md): what it has and
what it lacks. [Regulatory map](docs/regulatory-map.md): which guidance requirements the gate
checks. [Methods and notation](docs/methods.md): every model as an equation.

![Stat in the Loop overview: how it works, what it covers, and headline results](docs/statloop_overview.png)

<sub>Source: `docs/src/overview.html`. Re-render with headless Chrome at 1600×1290, scale factor 2. Container layout: [architecture](docs/architecture.md).</sub>

The worked use case is the **end-of-Phase-2 decision for a type 2 diabetes drug**: a new
incretin (a GLP-1-based drug, like semaglutide or tirzepatide) compared with semaglutide 1 mg.

**A real counterpart.** Roche's enicepatide (CT-388), a dual GLP-1/GIP agonist, is at this stage:
in Phase 2 in type 2 diabetes, HbA1c fell 2.65 points at 48 weeks on 24 mg
([Roche, September 2026](https://www.biospace.com/press-releases/ad-hoc-announcement-pursuant-to-art-53-lr-roche-announces-positive-phase-ii-results-for-dual-glp-1-gip-receptor-agonist-enicepatide-in-people-living-with-type-2-diabetes-and-overweight-or-obesity)).
StatLoop's drug stays hypothetical, with tirzepatide as the analogue for the prior; no Roche data
are used.

**Endpoints.**
- **HbA1c (primary):** the share of haemoglobin with glucose attached, reflecting average glucose
  over the previous two to three months; the standard primary endpoint for diabetes approval. The
  effect is the between-arm difference in change from baseline, in percentage points (SURPASS-2
  went from about 8.3% to 6.4% in 40 weeks).
- **Body weight (key secondary):** change from baseline in kg.
- **CGM time in range (key secondary):** percentage of time a continuous glucose monitor reads
  70–180 mg/dL (target above 70%); only patients wearing a monitor contribute.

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
| **Optional: interference audit** | For trials where units may affect each other (households, wards, transmission). Five agents with web search map the spillover channels, find how earlier trials handled them, and draft cluster-level designs for the statistician to review. Runs on the host, not in the sealed containers; its sample sizes are not yet checked by registry tools | [Interference module](docs/interference-optional.md) |
| **Module: DoubleVision (research agenda)** | Can evidence from before a trial (genetics, mechanistic models, imaging, world models) predict that trial's result, and how far should a design trust it? Each thread becomes a registry tool, scored like the NMA prior by predicting held-out trials. No code yet | [DoubleVision](docs/doublevision.md) |
| **Testing** | 168 R tests against closed forms and published designs (for example, SURPASS-2's sizing reproduced: 464 vs 468 per arm), 36 Python tests, 16 end-to-end checks through the gate; all run in CI | [Development and tests](docs/development.md) |

Everything above except the review agent and the interference audit runs without an LLM or API key, from a fixed seed.
Productivity gains for statisticians have not been measured yet.

For context, [AI and ML in clinical development](docs/ai-in-clinical-development.md) covers the
landscape, Genentech and Roche precedents, and how StatLoop compares with published agentic
trial-design systems, including where it is weaker.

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

Or run it as a phased workflow with statistician sign-off ([LangGraph](docs/architecture.md#phased-workflow-with-sign-off)).
The run stops after each phase until you approve it, send it back with a note, or stop:

```sh
docker compose run --rm agent statloop.agent.graph memo "Write a design memo for the new incretin vs semaglutide 1 mg"
docker compose run --rm agent statloop.agent.graph review "Review t2d/protocol_synopsis.md and t2d/sap.md"
```

To use Amazon Bedrock instead, set `STATLOOP_PROVIDER=bedrock` and `AWS_REGION`, plus AWS credentials.

Stop with `docker compose down`. Images stay cached; `docker system prune` reclaims the space.

## Roadmap

Verification work (a margin-provenance rule, machine-readable SAPs, signed sign-off) is in the
[regulatory map](docs/regulatory-map.md#next-steps); modelling and engineering work is in
[future avenues](docs/future-avenues.md).

Synthetic and public data only. Planned benefits are design goals, not demonstrated results.
