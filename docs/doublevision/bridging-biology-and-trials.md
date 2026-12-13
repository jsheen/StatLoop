# Bridging Molecular Biology and Clinical Trials

[← Back to the DoubleVision module](../doublevision.md)

A working research agenda on carrying what is known about a molecule (its target, genetics, mechanism, and imaging signatures) into the design and analysis of clinical trials, with causal inference as the connecting layer.

_Last updated: 2026-12-03_

---

## 1. Motivation

- Most drugs that enter clinical development fail, and the dominant cause of late-stage failure is **lack of efficacy**: the molecule's biology does not do in humans what discovery data suggested.
- Phase 2 is the most consistent bottleneck (industry success rates below ~30%).
- Three communities work on parts of this problem but rarely cite each other:
  1. **Genetic epidemiology**: drug-target Mendelian randomization (MR), genetic support for targets.
  2. **Pharmacometrics**: PK/PD, QSP (quantitative systems pharmacology), mechanistic virtual patients.
  3. **ML / computer vision**: trial outcome prediction from molecular features, digital pathology, imaging endpoints, data-driven digital twins and world models.
- **Thesis:** causal inference (identification, target trial emulation, the g-formula, surrogate validation) is the missing common language for joining these.

---

## 2. Research threads

### Thread A: MR-informed priors for trial design and probability of success (top priority)

**Idea.** Use drug-target MR estimates (cis-pQTL/eQTL instruments for the target) as *quantitative* informative priors on the treatment effect in Bayesian Phase 2/3 designs and probability-of-success (PoS) models, rather than as a binary "has genetic support" flag.

**What exists**
- Genetic support raises success probability about 2.6×, with the largest effect in Phases II/III (Minikel et al., *Nature* 2024).
- Phenome-wide MR atlas (CIPHER): 2,003 traits, about 69.7k gene–trait links; predicts which MR hits become approved drugs (AUC ≈ 0.79).
- "Cross-Design Evidence" (*Front. Pharmacol.* 2026): MR status vs. Phase III outcomes across 41 mechanism families and 10 domains, with an observational leg for triangulation.
- Cardiovascular concordance review: MR is strongest at **ruling targets out**; many trials still fail despite confirmed causal biomarkers.
- FDA draft guidance on Bayesian methods (Jan 2026) sets expectations for justified informative priors and simulated operating characteristics.

**Gap.** No work found that converts MR effect estimates into calibrated priors on trial effect sizes for design or PoS. This needs a deeper literature check before committing.

**Key methodological questions**
- [ ] How to map a lifelong genetic perturbation (MR) onto a short-term pharmacological effect (scale, timing, dose).
- [ ] How to discount the prior for pleiotropy, weak instruments, ancestry mismatch, and MR-vs-trial population differences (a transportability problem).
- [ ] How to handle prior–data conflict (dynamic borrowing, robust mixture priors).
- [ ] Asymmetry: should null MR evidence get more weight than positive MR evidence?

**Validation plan**
- [ ] Assemble target–indication pairs with both MR estimates and completed Phase 2/3 results (start from the Minikel and "Cross-Design" datasets; Open Targets; ClinicalTrials.gov).
- [ ] Retrospective test: does an MR-informed prior improve calibration of PoS and of effect-size predictions vs. (a) uninformative priors and (b) a binary genetic-support indicator?
- [ ] Simulate the operating characteristics (type I error, power, expected sample size) of MR-informed Bayesian designs.

---

### Thread B: Hybrid mechanistic + data-driven digital twins

**Idea.** Combine mechanistic QSP structure (drug–target binding, pathway dynamics) with data-driven patient models (Unlearn-style prognostic twins), so twins know *what the drug does* and can generalize to new molecules.

**What exists**
- QSP + AI/ML perspectives on coupling the two (2025).
- Regimen-aware forecasting for mechanistic virtual patients with time-series foundation models (ICLR 2026).
- Simulation-based inference for virtual patient generation (*Front. Syst. Biol.* 2024).
- Hybrid mechanistic–ML PK/PD review: credibility comes from validation rigor, not algorithmic novelty.
- Data-driven twins: Unlearn digital twins (PROCOVA, EMA-qualified), used as prognostic covariates and synthetic controls.

**Open questions**
- [ ] Causal identification for hybrid models: which parts are identified from data and which come from mechanistic assumptions?
- [ ] Validation: can hybrid twins reproduce known RCT effects better than pure ML or pure QSP?

---

### Thread C: Clinical world models with g-formula discipline

**Framing.** An action-conditioned patient world model trained on observational data is essentially a **parametric g-formula** at scale. The idea is old (Robins 1986). What's new is high-dimensional state and deep sequence models. The design space the simulations feed is high-dimensional too ([future avenues](../future-avenues.md#trial-design-is-itself-a-high-dimensional-problem)).

**What exists**
- "One Patient, Two Futures" (NeurIPS 2026): an ICU world model reproduced the direction of lactated Ringer's vs. saline RCT effects.
- EHRWorld (2026): patient-centric world model trained under a causal sequential paradigm to reduce long-horizon error.
- CHDT: intervention-conditioned human digital twin generator for in-silico trials.
- Earlier deep g-computation: G-Net, Counterfactual Recurrent Network, Causal Transformer.

**Open problems (the contribution)**
- [ ] Natural course diagnostics for high-dimensional world models.
- [ ] Positivity checks: detecting simulated strategies the data don't support.
- [ ] The g-null paradox with flexible models.
- [ ] Uncertainty quantification when bootstrapping is infeasible.
- [ ] **Representation and identification:** what must a learned latent state satisfy for sequential exchangeability to hold given that latent? (An encoder that drops confounder information biases simulations silently.)
- [ ] RCT benchmarking protocol, in the spirit of RCT-DUPLICATE but for world models.

**Caution from computer vision.** Realism metrics (FID-style, reconstruction error) test observational fidelity, not causal correctness. JEPA-style "ignore unpredictable detail" may discard confounders.

---

### Thread D: Computer vision as the biology-to-trial bridge

**Three stages**

| Stage | Example | Status | Causal gap |
|---|---|---|---|
| Preclinical | Cell Painting: liver toxicity (Broad / OASIS, *Cell Systems*), cardiotoxicity (76% match to clinical labels), MorphADMET (2026 preprint) | Validated in vitro | Rarely validated against **human trial outcomes** |
| Patient selection | ENLIGHT–DeepPT (H&E → inferred transcriptome → response; OR 2.28), BRIDGE-Slide (*Ann Oncol* 2026), Path-IO (AACR 2026) | Retrospective cohorts | **Prognostic vs. predictive** confusion; needs randomized or emulated-trial evaluation |
| Endpoints | AIM-NASH (first FDA-qualified AI drug development tool, Dec 2025); Friends of Cancer Research AI tumor assessment roadmap (2026) | Entering regulation | **Surrogacy**: precise measurement ≠ predicts clinical benefit |

**Observations**
- Routing images through a molecular layer (slide → expression → response) beat direct slide → response models in two studies.
- Open idea: morphological embeddings as a **shared representation** across preclinical (compound effect on cells) and clinical (tumor state) stages, which could condition mechanism-aware world models.

**Open questions**
- [ ] Evaluate a slide-based response model as *predictive* (treatment × biomarker interaction) using RCT data, not just prognostic.
- [ ] Link Cell Painting signatures of approved and failed drugs to their trial outcomes (efficacy and safety).

---

### Thread E (supporting): Verification of target trial emulation designs

- Layer 1: a protocol DSL plus a static checker (time-zero alignment, eligibility/assignment measurable at time zero, censoring rules).
- Layer 2: Lean proofs of identification given the stated assumptions (build on **Causalean / CausalForge**).
- Layer 3: code-to-spec conformance through property-based tests and simulations with planted biases.
- Benchmark: published TTE designs with injected flaws; score an auditor agent.

---

## 3. Prioritization

| Thread | Novelty | Feasibility (6 mo) | Data access | Industry relevance |
|---|---|---|---|---|
| A. MR-informed priors | High | High | Public (GWAS, Open Targets, CT.gov) | High (PoS, Bayesian designs) |
| D. CV predictive validation | Medium–High | Medium | Needs RCT slides or imaging | High (oncology) |
| C. World model diagnostics | High | Medium | MIMIC / public EHR | Medium–High |
| E. TTE verification | High | Medium | Published designs | Medium |
| B. Hybrid twins | Medium | Low–Medium | QSP models are hard to obtain | Medium |

**Start with Thread A.**

---

## 4. Next steps

- [ ] Deeper literature search: "Mendelian randomization" + "prior" + ("trial design" OR "probability of success" OR "power").
- [ ] Download Minikel et al. supplementary data; inspect target–indication–phase structure.
- [ ] Pull cis-pQTL instruments (e.g., UKB-PPP, deCODE) for a pilot set of ~20 targets with completed Phase 2/3 trials.
- [ ] Draft the mapping from MR estimate to trial effect-size prior (scale conversion, discounting).
- [ ] Simulation study skeleton: operating characteristics of an MR-informed Bayesian design.
- [ ] Identify a collaborator in genetic epidemiology or pharmacometrics.

---

## 5. References

**Genetics / MR**
- Minikel EV et al. Refining the impact of genetic evidence on clinical success. *Nature* 2024. https://www.nature.com/articles/s41586-024-07316-0
- Phenome-wide MR atlas (CIPHER). https://pmc.ncbi.nlm.nih.gov/articles/PMC12799792
- Cross-Design Evidence: MR status and Phase III outcomes. *Front. Pharmacol.* 2026. https://www.frontiersin.org/journals/pharmacology/articles/10.3389/fphar.2026.1933481/abstract
- MR applied to drug development in cardiovascular disease (review).
- Drug target MR: practical considerations. https://pmc.ncbi.nlm.nih.gov/articles/PMC11481744
- Genomics-assisted drug development and MR. https://pmc.ncbi.nlm.nih.gov/articles/PMC8805642
- Fulfilling the promise of Mendelian randomization (critique). https://www.biorxiv.org/content/10.1101/018150.full.pdf
- FDA draft guidance: Use of Bayesian Methodology in Clinical Trials (Jan 2026). https://www.fda.gov/regulatory-information/search-fda-guidance-documents/use-bayesian-methodology-clinical-trials-drug-and-biological-products

**QSP / hybrid twins**
- Coupling QSP to ML/AI. https://pmc.ncbi.nlm.nih.gov/articles/PMC12342010
- Regimen-aware forecasting for mechanistic virtual patients (ICLR 2026). https://iclr.cc/virtual/2026/10013843
- Building virtual patients using simulation-based inference. https://www.frontiersin.org/journals/systems-biology/articles/10.3389/fsysb.2024.1444912/full
- From virtual patients to digital twins in immuno-oncology. https://pmc.ncbi.nlm.nih.gov/articles/PMC11252162
- Unlearn research (digital twins, PROCOVA). https://www.unlearn.ai/research

**World models / g-formula**
- One Patient, Two Futures (NeurIPS 2026). https://neurips.cc/virtual/2026/175522
- EHRWorld. https://arxiv.org/abs/2602.03569
- Intervention-conditioned human digital twin generator (CHDT). https://arxiv.org/pdf/2610.40664
- Towards World Models in Biomedical Research. https://arxiv.org/pdf/2606.05925

**Trial outcome prediction**
- HINT (Fu et al., *Patterns* 2022). https://arxiv.org/abs/2102.04252
- PyTrial benchmark. https://arxiv.org/pdf/2306.04018
- LINT (biologics). https://arxiv.org/html/2405.06662v1

**Computer vision**
- Cell Painting in primary human hepatocytes. https://pmc.ncbi.nlm.nih.gov/articles/PMC11785178/
- Broad / OASIS Cell Painting toxicity. https://www.broadinstitute.org/news/scalable-cell-imaging-method-could-help-make-drug-safety-testing-faster-cheaper
- Cardiomyocyte organelle profiling. https://www.frontiersin.org/articles/10.3389/ftox.2025.1644119/full
- MorphADMET (preprint). https://www.preprints.org/manuscript/202610.2361
- ENLIGHT–DeepPT. https://pmc.ncbi.nlm.nih.gov/articles/pmid/38961276
- BRIDGE-Slide (*Ann Oncol* 2026). https://pubmed.ncbi.nlm.nih.gov/42203036/
- Path-IO (AACR 2026). https://www.eurekalert.org/news-releases/1124824
- FDA qualifies AIM-NASH. https://www.fda.gov/drugs/drug-safety-and-availability/fda-qualifies-first-ai-drug-development-tool-will-be-used-mash-clinical-trials
- Friends of Cancer Research: AI-enabled tumor assessment white paper (2026). https://friendsofcancerresearch.org/wp-content/uploads/Leveraging-AI-Enabled-Tumor-Assessment-Tools-on-Radiological-Images-to-Evaluate-Treatment-Effect-and-Support-Clinical-Trial-Endpoints-in-Solid-Tumors.pdf

**Verification**
- CausalForge / Causalean (Lean library for causal inference). https://arxiv.org/pdf/2607.22511
- TrialCalibre1 (NeurIPS 2026). https://neurips.cc/virtual/2026/175506
