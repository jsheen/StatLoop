# Module (research agenda): DoubleVision

[← Back to README](../README.md)

**Status: research agenda, no code yet.** Formerly a separate repository; now a StatLoop module.
Its threads become registry tools one at a time (see [How it plugs into StatLoop](#how-it-plugs-into-statloop)).

Exploring how biological and machine-learning evidence (genetics, mechanistic pharmacology
models, computer vision, world models) can be fed into clinical trials through digital twins and
informative priors. The two worlds are largely separate: discovery teams know a lot about a
molecule before it reaches patients, and trial design uses little of it.

![DoubleVision: linking the drug discovery world with the clinical trial world](doublevision/overview.png)

<sub>Source: `docs/src/doublevision_overview.html`. Re-render with headless Chrome at 1600×900, scale factor 2.</sub>

This module is a map: of the pipeline from molecule to approved drug, of where each kind of
evidence could enter it, and of how I might contribute to each part. The full research agenda,
with references, is [`bridging-biology-and-trials.md`](doublevision/bridging-biology-and-trials.md); a wider
landscape of causal inference and AI is in [`causal-inference-and-ai.md`](doublevision/causal-inference-and-ai.md).

## Where this sits: translational medicine

The field is **translational medicine**: the hand-off from discovery into the clinic. In industry
it lives in early-development units, alongside clinical pharmacology and model-informed drug
development (MIDD). Roche, for example, has two, each taking molecules from discovery to about
Phase 2 proof of concept before Roche's product development runs the late-stage trials:

- **pRED (Pharma Research and Early Development)**, Roche's unit in Basel, works across oncology,
  neuroscience, immunology, infectious diseases, ophthalmology, and cardiovascular, renal and
  metabolic disease.
- **gRED (Genentech Research and Early Development)**, Genentech's unit in South San Francisco,
  works mainly in oncology, immunology, neuroscience, infectious diseases and ophthalmology, much
  of it with antibody drugs, and runs large machine-learning efforts such as "lab in the loop".

Those groups already do much of the surrounding work: biomarker strategy and patient selection,
first-in-human studies, dose selection, and genetics as a yes/no or qualitative input to target
choice.

What I have not found in the published literature is the step this module is about: turning
pre-trial evidence into **calibrated, quantitative** inputs to Phase 2/3 design (a prior on the
effect size, a prognostic covariate, a simulated arm) and **checking them against completed
trials**. Companies may do some of this internally without publishing it, so the claim is about
published methods and validation.

## The pipeline, and where each thread enters

| Stage | What happens | Decision made | Threads that enter |
|---|---|---|---|
| Target discovery and validation | Pick a target and a molecule | Which target, for which disease | **A** genetics |
| Preclinical | Lab and animal studies, toxicity | Safe enough for humans? | **D** Cell Painting, toxicity from images |
| Phase 1 | Safety and PK in a few people | Dose range | **B** PK/PD, QSP |
| Phase 2 | Dose finding, proof of concept; the stage where most drugs fail | Go or no-go to Phase 3 | **A** priors, **B** mechanistic twins |
| End of Phase 2 → Phase 3 design | Size the trial, choose who enrols and how it is analysed | Design and probability of success | **A** priors, **C** world models, **D** image-based covariates and enrichment |
| Phase 3 | Confirmatory trial | Does it work? | **D** imaging endpoints |
| Approval and Phase 4 | Regulatory review, real-world use | Label, rollout | **C** world models, **E** target trial emulation |

## Each thread is a research area of its own

The threads belong to different fields, with their own methods, data and communities. I don't
need to master them all; I need to understand each well enough to see where a contribution fits.

| Thread | Field it belongs to | Its core question | Where I could contribute |
|---|---|---|---|
| **A. Genetic priors** | Genetic epidemiology (Mendelian randomization), Bayesian trial design | How much does lifelong genetic variation in a target predict a drug's effect on that target? | Turn MR estimates into a calibrated prior on the trial effect size; score it against completed Phase 2/3 trials |
| **B. Hybrid mechanistic twins** | Pharmacometrics, quantitative systems pharmacology (QSP), MIDD | Can a model of what the drug does in the body, joined to data-driven patient models, predict a new molecule's effect? | Check whether hybrid twins reproduce known trial results better than purely mechanistic or purely ML models |
| **C. Clinical world models** | Causal inference (the g-formula, Robins 1986) and ML sequence models | When does a model trained on health records simulate a treatment strategy correctly? | Diagnostics: natural-course checks, positivity, uncertainty, and benchmarking against randomized trials |
| **D. Computer vision** | Computational pathology, medical imaging, high-content screening | Do image signatures predict a patient's outcome (prognostic) or their response to treatment (predictive)? | Image-based prognostic covariates (see below); testing whether "predictive" models really are, using randomized data |
| **E. Verifying trial emulations** (supporting) | Causal inference methodology, formal verification | Is an emulated trial's design free of avoidable biases, such as misaligned time zero? | A checker for emulation protocols, scored on published designs with planted flaws |

## What ties them together

Most of the threads share one question:

> **Can evidence gathered before a trial predict that trial's result, and how much should a trial design trust it?**

Each of threads A–D is a different *source* of that evidence, and all can be scored the same way:
predict completed trials held out of the fit, and score the predictions (log predictive score,
calibration, coverage), against a vague prior and against the yes/no "genetic support" flag.
Thread E supports this rather than being one of the sources. StatLoop's
[evidence and priors](evidence-and-priors.md) work does this kind of check for priors from a
network meta-analysis, so the scoring machinery partly exists.

**Where vision fits most naturally.** Prognostic covariate adjustment, the approach behind
Unlearn's PROCOVA (qualified by the EMA): a model predicts each patient's outcome from their
baseline images, and the analysis adjusts for that prediction. Randomization keeps the treatment
effect unbiased even if the model is wrong; a bad model only costs precision. The sample-size
saving is roughly 1 − R² of the prediction, so the benefit is directly measurable. The hard part
is data: trials, or close stand-ins such as ADNI, with baseline imaging.

## Where to start

1. **Thread A**, as the agenda's prioritization recommends: the data are public (GWAS, Open
   Targets, ClinicalTrials.gov), and an MR-informed prior can feed StatLoop's assurance tools.
2. **Thread D** as the second evidence source, through image-based covariate adjustment.
3. The others as I learn each field.

The agenda's references are mostly 2025–2026 papers that I have not all checked; verify them
before relying on them.

## How it plugs into StatLoop

DoubleVision asks whether evidence gathered before a trial predicts that trial's result; StatLoop
is where the answer is computed and checked. Each thread becomes a registry tool, with a gate
rule, when it has code:

| Thread | Becomes | Gate rule |
|---|---|---|
| A. Genetic priors | `mr_prior` (drug-target MR → prior on the effect), scored with the same leave-one-trial-out test as the NMA prior | Extend rule 7: a prior may come from `nma` or `mr_prior` in the same session |
| B. Mechanistic twins | extends the [PK/PD module](pkpd-optional.md) | — |
| C. Clinical world models | not yet planned as a tool | — |
| D. Computer vision | prognostic covariate adjustment in the design tools, with the 1 − R² saving and type I error checked | — |
| E. Emulation checks | `emulation_check` | New rule: a prior or assumption from a trial emulation is blocked unless the emulation passes the checklist |

Until then, the planned chat's `scout_improvements` module reads these pages and suggests which
threads could improve the current design, labelled unverified
([chat plan](chat-orchestrator.md#doublevision-the-improvement-scout)).
