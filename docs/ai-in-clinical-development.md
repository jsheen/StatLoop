# AI and ML in clinical development: emerging areas and precedents

[← Back to README](../README.md)

A short map of where AI and ML are used in clinical development, what Genentech and Roche have
done so far, and where StatLoop fits. Claims marked *vendor-reported* come from the company that
built the tool and have not been independently evaluated.

## Emerging areas

Roughly ordered from most established to most experimental.

| Area | What it covers | Example |
|---|---|---|
| **1. Trial operations** | Site ranking, enrolment forecasting, finding eligible patients in EHR and claims data | Amgen's ATOMIC ranks sites using EHR and claims data; used in cardiometabolic, dermatology and oncology trials ([Amgen](https://www.amgen.com/stories/2025/04/follow-the-data)) |
| **2. Documents (NLP, then LLMs)** | Extracting structure from protocols; drafting protocols, study reports and submissions | AstraZeneca wrote two protocols with a Claude-based authoring tool, with about 50% time saved for clinical scientists and medical writers, *vendor-reported* ([Deloitte](https://www.deloitte.com/global/en/what-we-do/case-studies-collection/astrazeneca-case-study.html)) |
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

**Common threads.** These projects treat statistics, data and AI together. They pair new data
sources (EHR, sensors) with methods that regulators can audit (propensity matching, Bayesian
borrowing, reliability studies). And they report limits: the external-control comparison that
did not fully replicate, and digital endpoints that remain exploratory.

## Where StatLoop fits

| Area | StatLoop component |
|---|---|
| 1. Trial operations | [Site selection](site-selection.md): enrolment speed vs representativeness from public data |
| 2. Documents | [Review agent](review-benchmark.md): checks a protocol and SAP through a policy gate |
| 3. Design and analysis | [Evidence-based priors](evidence-and-priors.md), [design efficiency](design-efficiency.md), [longitudinal design](longitudinal.md) |
| Regulatory credibility | Every number from validated, tested code; an audit log with provenance; a human sign-off at both ends ([architecture](architecture.md)) |

StatLoop's design follows the FDA credibility framework: the LLM never computes anything that
reaches a decision. Instead it calls registry tools whose context of use, validation and
assumptions are recorded with each result.
