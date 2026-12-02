# StatLoop and published agentic workflows for trial design

[← Back to README](../README.md)

How StatLoop compares with agentic or LLM-assisted trial-design systems that companies and
academic groups have published or described. Little has been published on agents for
**Phase 3 statistical design** specifically: most industry systems draft documents or plan
operations, and most academic systems are evaluated on benchmarks rather than in use.
*Self-reported* marks results from the company that built or sells the tool.

## The systems

| System | Who | What it does in trial design | How numbers are produced | Published evaluation |
|---|---|---|---|---|
| **gRED Research Agent** | Genentech, on Claude in Amazon Bedrock | Searches literature and internal data; moving to specialised sub-agents and, per AWS, towards study design support | Retrieval and summarisation | Qualitative only: "weeks to minutes", self-reported ([AWS](https://aws.amazon.com/solutions/case-studies/genentech-generativeai-case-study/)) |
| **Protocol authoring** | AstraZeneca with Deloitte, on Claude | Drafts protocol sections for new studies, with human review | LLM drafting | Two protocols, about 50% time saved, self-reported ([Deloitte](https://www.deloitte.com/global/en/what-we-do/case-studies-collection/astrazeneca-case-study.html)) |
| **Intelligent Decision System** | Novartis, on AWS | A "computational twin" for trial planning: test site and operational decisions before committing | Predictive models and simulation of trial operations | Conference talks; partly on demo data ([AWS 2026](https://aws.amazon.com/blogs/industries/highlights-from-clinical-trials-at-the-2026-aws-life-sciences-symposium/); [Novartis](https://www.novartis.com/stories/smarter-decisions-scale-how-novartis-using-ai-advance-rd)) |
| **East Horizon assistants** | Cytel | Cyrus answers design questions; RCACTS (GPT-4o) writes R code for custom simulations, which the statistician reviews | Cytel's simulation engine; LLM-written code reviewed by a human | Descriptive ([Cytel](https://cytel.com/perspectives/ai-in-clinical-trial-design-workflow-impact-context-engineering-and-grounded-assistants/)) |
| **Study Designer** | Faro Health | Structures the protocol as data and scores complexity and patient burden | Rules and models over structured protocol data | A Merck exercise saved over $65M, sponsored and self-reported ([Fierce Pharma](https://www.fiercepharma.com/editorial/changing-clinical-protocols-from-documents-to-data)) |
| **PowerGPT** | Academic (Chen et al.) | Agent for power and sample-size calculation | LLM selects the test; statistical routines compute | **Randomised user study**: accuracy 94.1% vs 55.4%, 4.0 vs 9.3 min per task ([arXiv 2509.12471](https://arxiv.org/abs/2509.12471)) |
| **EmulatRx** | Cornell / Weill Cornell | Five agents: generate a protocol, find the cohort in EHR data, emulate the target trial, refine | Target trial emulation on real-world data | Reproduced many historical trial effects; authors call for wider validation ([Nature Communications 2026](https://www.nature.com/articles/s41467-026-74501-2); [preprint](https://www.medrxiv.org/content/10.1101/2025.04.17.25326033.full.pdf)) |
| **ClinicalReTrial** | Academic | Self-improving agent that redesigns failed protocols (diagnose, modify, evaluate) | An outcome-prediction model scores each redesign | 83.3% of trials "improved" according to the predictor, on TrialBench ([arXiv 2601.00290](https://arxiv.org/abs/2601.00290)) |
| **TrialMind** | Academic | Evidence synthesis: search, screen and extract trial results for meta-analysis | LLM extraction; standard meta-analysis | Benchmark of 870 studies; user study: 44% time saved in screening, 63% in extraction ([npj Digit Med 2025](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12331930/)) |
| **ClinProt.ai** | PharmaSUG 2026 paper | Protocol, SAP and TFL-validation agents from a trial title | LLM drafting | Conference paper ([PharmaSUG](https://pharmasug.org/proceedings/2026/PO/PharmaSUG-2026-PO-395.pdf)) |

## How StatLoop differs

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

## What to borrow

- **A randomised user study** like PowerGPT's for the planned productivity measure: reviewers
  with and without the tool, scored on defects found and time.
- **TrialMind-style extraction** to build evidence files, which are now verified by hand, keeping
  the human check on every number.
- **Target trial emulation** (EmulatRx) as a second source for the prior where real-world data
  exist, judged by the same leave-one-out test.
- **Structured protocols** (Faro) match the roadmap item on protocol digitisation, so the review
  agent could check fields instead of text.
- **Operational simulation** (Novartis) is where the [site selection](site-selection.md) work
  would grow: enrolment, site dropout and amendments in one model.
