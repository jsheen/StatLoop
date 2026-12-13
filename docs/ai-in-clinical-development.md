# AI and ML in clinical development: landscape, precedents and comparison

[← Back to README](../README.md)

Where AI and ML are used in clinical development, what Genentech and Roche have done, how
StatLoop compares with published agentic trial-design systems, and where it is weaker. Claims marked *vendor-reported* come from the company that
built the tool and have not been independently evaluated.

## Emerging areas

Roughly ordered from most established to most experimental.

| Area | What it covers | Example |
|---|---|---|
| **1. Trial operations** | Site ranking, enrolment forecasting, finding eligible patients in EHR and claims data | Amgen's ATOMIC, an ML model over hundreds of factors (protocol, site history, EHR and claims data), ranks sites with a representation scorecard alongside; top-ranked sites enrolled "up to three times faster" than lower-ranked ones in 13 studies, a comparison by rank with no before-and-after baseline ([Emerj, 2026](https://emerj.com/artificial-intelligence-at-amgen-two-use-cases/)) |
| **2. Documents (NLP, then LLMs)** | Extracting structure from protocols; drafting protocols, study reports and submissions | AstraZeneca wrote two protocols with a Claude-based authoring tool, with about 50% time saved for clinical scientists and medical writers, *vendor-reported* ([Deloitte](https://www.deloitte.com/global/en/what-we-do/case-studies-collection/astrazeneca-case-study.html)). Amgen built Catalyst Copilot, a retrieval agent over its curated R&D knowledge, in about six weeks; no figures for time saved or accuracy were published ([Emerj, 2026](https://emerj.com/artificial-intelligence-at-amgen-two-use-cases/)) |
| **3. Trial design and analysis** | Prognostic covariate adjustment, subgroups and enrichment, external controls, simulation-based design | The EMA qualified Unlearn's PROCOVA (prognostic scores from "digital twins" used for covariate adjustment) for Phase 2 and 3 trials with continuous outcomes in 2022 ([Unlearn summary](https://www.unlearn.ai/resources/summary-of-the-ema-september-2022-qualification-opinion-for-procova-tm)) |
| **4. Real-world data processing** | NLP on EHR text to extract progression, response, biomarkers, line of therapy | The infrastructure behind Flatiron-style datasets and most external controls |
| **5. Digital endpoints** | Wearables, smartphone tests, speech, imaging and digital pathology as endpoints or for patient selection | Roche's Floodlight (MS) and PD Mobile App (below) |
| **6. Safety and data quality** | Anomaly detection for risk-based monitoring, automated data cleaning, pharmacovigilance signal detection | Mostly operational tools; few peer-reviewed evaluations |
| **7. Strategic decisions** | Probability-of-success forecasting, portfolio prioritisation, regulatory submissions | Mostly company talks and consultancy case studies |

**How regulators view it.** FDA's January 2025 draft guidance on AI to support regulatory
decisions for drugs and biologics sets out a risk-based *credibility* framework: model risk
depends on the model's influence and the consequence of the decision, judged for a specific
context of use ([FDA](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/considerations-use-artificial-intelligence-support-regulatory-decision-making-drug-and-biological)).
It excludes discovery and purely operational uses such as drafting a submission. In practice, the
closer a model gets to the primary efficacy analysis or a labelling claim, the more validation and
documentation it needs.

**Where the gaps are.** Areas 1, 2, 4 and 6 have the most deployed tools, and they are mostly
about efficiency. Area 3 has the most methodological room and the hardest validation problems:
prognostic models inside the analysis, causal ML for heterogeneous effects, evidence-based priors,
and simulation-based decisions. That is where causal inference and trial simulation combine with
generative AI.

## Precedents at Genentech and Roche

| Year | What | What the data scientists did | Source |
|---|---|---|---|
| 2018– | **Flatiron Health** (acquired by Roche in 2018) | Built external controls from EHR-derived data. For mosunetuzumab in relapsed follicular lymphoma, a Flatiron external control suggested higher complete response and longer survival than real-world care. A separate analysis with a different real-world cohort did not fully replicate the comparison | [ASH 2022 poster](https://medically.gene.com/content/dam/pdmahub/restricted/haematology/ash-2022/ASH-2022-poster-mcgough-an-external-control-for-mosunetuzumab.pdf); [LEO comparison](https://pubmed.ncbi.nlm.nih.gov/38031804/) |
| 2018– | **FDA Complex Innovative Design pilot** | Proposed a 1L DLBCL Phase 3 that borrows propensity-matched external controls for overall survival through a Bayesian commensurate prior | [FDA case study](https://www.fda.gov/media/182238/download) |
| c. 2018– | **Floodlight (MS) and the PD Mobile App** | Built smartphone and smartwatch tests as digital outcome measures. In the Phase 2 PASADENA trial, sensor features showed good-to-excellent test–retest reliability (median ICC 0.9). These are still exploratory endpoints | [PD reliability study](https://pmc.ncbi.nlm.nih.gov/articles/PMC9287320); [PASADENA digital outcomes](https://pubmed.ncbi.nlm.nih.gov/40523921/) |
| 2021– | **Prescient Design** (acquired by Genentech) | "Lab in the loop": models trained on experimental data propose antibodies, the lab tests them, and the results retrain the models. The team grew to about 80 people and more than 20 models | [ICLR 2024 talk](https://iclr.cc/virtual/2024/invited-talk/21801); [Endpoints](https://endpts.com/?p=439686) |
| c. 2021– | **Open-source clinical reporting** | Roche co-developed `admiral` (ADaM datasets, with GSK) and developed `teal` (interactive review apps) in the pharmaverse, part of the industry move to R for regulatory submissions | [Posit](https://posit.co/blog/pharmaverse-packages-for-clinical-reporting-workflows); [pharmaverse eSub](https://pharmaverse.github.io/examples/esub/esub.html) |
| 2022 | **Protocol information extraction** | Used programmatic labelling (Snorkel Flow) to extract eligibility criteria and chronic-condition entities from protocol PDFs; 95–99% model accuracy, *vendor-reported* | [Snorkel case study](https://snorkel.ai/blog/genentech-clinical-trial-analytics-case-study/) |
| 2024– | **gRED Research Agent** | An agent on Claude in Amazon Bedrock that searches literature and internal data for research questions, moving towards specialised sub-agents | [AWS case study](https://aws.amazon.com/solutions/case-studies/genentech-generativeai-case-study/) |

## Published agentic trial-design systems

Little has been published on agents for **Phase 3 statistical design** specifically: most
industry systems draft documents or plan operations, and most academic systems are evaluated on
benchmarks rather than in use. Genentech's gRED agent and AstraZeneca's protocol tool are above.

| System | Who | What it does in trial design | How numbers are produced | Published evaluation |
|---|---|---|---|---|
| **Intelligent Decision System** | Novartis, on AWS | A "computational twin" for trial planning: test site and operational decisions before committing | Predictive models and simulation of trial operations | Conference talks; partly on demo data ([AWS 2026](https://aws.amazon.com/blogs/industries/highlights-from-clinical-trials-at-the-2026-aws-life-sciences-symposium/); [Novartis](https://www.novartis.com/stories/smarter-decisions-scale-how-novartis-using-ai-advance-rd)) |
| **East Horizon assistants** | Cytel | Cyrus answers design questions; RCACTS (GPT-4o) writes R code for custom simulations, which the statistician reviews | Cytel's simulation engine; LLM-written code reviewed by a human | Descriptive ([Cytel](https://cytel.com/perspectives/ai-in-clinical-trial-design-workflow-impact-context-engineering-and-grounded-assistants/)) |
| **Study Designer** | Faro Health | Structures the protocol as data and scores complexity and patient burden | Rules and models over structured protocol data | A Merck exercise saved over $65M, sponsored and self-reported ([Fierce Pharma](https://www.fiercepharma.com/editorial/changing-clinical-protocols-from-documents-to-data)) |
| **PowerGPT** | Academic (Chen et al.) | Agent for power and sample-size calculation | LLM selects the test; statistical routines compute | **Randomised user study**: accuracy 94.1% vs 55.4%, 4.0 vs 9.3 min per task ([arXiv 2509.12471](https://arxiv.org/abs/2509.12471)) |
| **EmulatRx** | Cornell / Weill Cornell | Five agents: generate a protocol, find the cohort in EHR data, emulate the target trial, refine | Target trial emulation on real-world data | Reproduced many historical trial effects; authors call for wider validation ([Nature Communications 2026](https://www.nature.com/articles/s41467-026-74501-2); [preprint](https://www.medrxiv.org/content/10.1101/2025.04.17.25326033.full.pdf)) |
| **ClinicalReTrial** | Academic | Self-improving agent that redesigns failed protocols (diagnose, modify, evaluate) | An outcome-prediction model scores each redesign | 83.3% of trials "improved" according to the predictor, on TrialBench ([arXiv 2601.00290](https://arxiv.org/abs/2601.00290)) |
| **TrialMind** | Academic | Evidence synthesis: search, screen and extract trial results for meta-analysis | LLM extraction; standard meta-analysis | Benchmark of 870 studies; user study: 44% time saved in screening, 63% in extraction ([npj Digit Med 2025](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12331930/)) |
| **ClinProt.ai** | PharmaSUG 2026 paper | Protocol, SAP and TFL-validation agents from a trial title | LLM drafting | Conference paper ([PharmaSUG](https://pharmasug.org/proceedings/2026/PO/PharmaSUG-2026-PO-395.pdf)) |
| **N-Power AI** | Academic | Three agents choose the statistical test and R function for power and sample size, then run it | LLM selects; R computes | Six scenarios checked against R output ([bioRxiv 2025](https://www.biorxiv.org/content/10.1101/2025.02.06.636776v1.full)) |
| **BACTA-GPT** | Cytel | Fine-tuned GPT-3.5 turns a natural-language request into R/JAGS code for a Bayesian adaptive design and simulates its operating characteristics | LLM-written code | Proof of concept; the authors flag validation as open ([arXiv 2507.02130](https://arxiv.org/abs/2507.02130v1)) |
| **TrialGenie** | Academic | Five agents (Supervisor, Trialist, Informatician and others) generate and refine protocols with real-world data | LLM agents over real-world data | Preprint ([PDF](https://surajraj99.github.io/files/pubs/2025-04-20-trial_genie.pdf)) |

Related evaluations, not systems:

- **TrialAgentBench**: 3,072 tasks scoring agents on trial evidence analysis and development
  decisions at different budgets ([arXiv 2611.30916](https://arxiv.org/pdf/2611.30916v1)). A
  possible external benchmark for StatLoop.
- **Claude on a clinical analysis (JMIR 2026)**: chat, code and autonomous modes compared with a
  validated R analysis from a published study, documenting failure modes
  ([JMIR](https://www.jmir.org/2026/1/e99597)). Evidence for why numbers should come from tools.
- **LLM-elicited priors**: how many patients an LLM-derived prior could save
  ([arXiv 2509.04250](https://arxiv.org/pdf/2509.04250)). The prior comes from the LLM rather than
  from scored evidence, the opposite of StatLoop's rule 7.

These summaries come from abstracts and preprint pages; check the full texts before citing them.

## Why there is no head-to-head benchmark

A direct benchmark against these systems is not possible at the moment. The industry systems
(Novartis, AstraZeneca, Cytel, Faro) are proprietary, and none has published a benchmark dataset or
results that could be reproduced. The academic systems do different tasks: ClinicalReTrial predicts
trial outcomes and TrialMind extracts evidence. PowerGPT is public, but it covers only sample-size
calculation, the simplest part of StatLoop. The feasible comparison is an ablation on StatLoop's own
[seeded-defect benchmark](review-benchmark.md): plain Claude, Claude with the tools but no policy
gate, and full StatLoop, scored on defects found and false alarms. That tests the claim that the gate
and validated tools make the agent more reliable. It calls the Claude API and has not been run.

## How StatLoop differs

StatLoop covers areas 1 ([site selection](site-selection.md)), 2 ([review agent](review-benchmark.md)) and 3 ([priors](evidence-and-priors.md), [design efficiency](design-efficiency.md), [longitudinal design](longitudinal.md)). Its design follows the FDA credibility framework: the LLM never computes anything that reaches a decision.

| | Typical published system | StatLoop |
|---|---|---|
| **Who computes** | The LLM drafts text or writes code; a model or engine computes | The LLM never computes a number that reaches a decision. It calls registry tools (validated R) through a policy gate ([architecture](architecture.md)) |
| **From evidence to design** | Evidence synthesis (TrialMind) and sizing (PowerGPT) are separate tools | One chain: published trials → NMA prior → assurance → longitudinal design → sites, with each result citing the run it came from |
| **Estimands** | Rarely explicit | Both ICH E9(R1) estimands throughout; the gate refuses to pool them without a stated reason |
| **Type I error** | Not usually checked | A null scenario runs with every design; the gate blocks a power finding without one |
| **Priors** | Point guesses or not discussed | Validated by leave-one-trial-out prediction; covariates that predict worse are rejected |
| **Human role** | Reviewer of drafts | The statistician frames the question and signs off; every finding needs a citation and a run |
| **Checking the checker** | Benchmarks of the LLM | The statistics are tested against closed forms; comparing the closed form with simulation found and fixed a real estimator bug ([design efficiency](design-efficiency.md)) |

## Where StatLoop is weaker

- **No user evaluation.** PowerGPT ran a randomised study with real users; StatLoop's agent
  benchmark is ready but not run, and productivity is not measured ([review benchmark](review-benchmark.md)).
- **Public summary data only.** EmulatRx and Novartis's system use patient-level and operational
  data; StatLoop uses 9 published trials and public county and site data.
- **One indication.** Everything is built for type 2 diabetes with HbA1c.
- **No drafting.** It reviews a protocol and SAP but does not write them, unlike the AstraZeneca
  tool or ClinProt.ai.
- **Not deployed.** The industry systems run inside company platforms; StatLoop is a prototype.

Ideas worth borrowing from these systems are in [Future avenues](future-avenues.md).
