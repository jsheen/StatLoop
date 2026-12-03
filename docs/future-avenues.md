# Future avenues

[← Back to README](../README.md)

Nothing on this page is implemented unless it says so: heterogeneous effects, drug interactions,
future ML, then causal inference and AI more broadly.

## Heterogeneous effects

### What exists now

| Where | What it does | Limit |
|---|---|---|
| [Prior (meta-regression)](evidence-and-priors.md) | Tests whether the effect varies across trials with background insulin or baseline HbA1c | Both covariates were rejected: they predicted held-out trials worse (72% coverage vs 89%). With 8–9 trials, only large between-trial differences are detectable, not between-patient ones |
| [Longitudinal simulation](longitudinal.md) | Patient-level response (`sd_change`); `baseline_slope` lets the effect grow with baseline HbA1c | `baseline_slope` defaults to 0 and no benchmark varies it |
| [Site selection](site-selection.md) | Assumes the effect varies smoothly with geography (`effect_sd` 0.1 over about 500 km) and spreads sites to estimate the national average | The variation is assumed, not estimated; it measures representativeness, not subgroup effects |
| [Review agent](review-benchmark.md) | Can flag subgroup and multiplicity problems in a SAP | Reads documents; computes nothing about subgroups |

### Next: subgroup assurance in `design_longitudinal`

The question a Phase 3 team asks: *with 400 per arm, how likely is a consistent effect across
the prespecified subgroups, and how likely is an apparent inconsistency by chance alone?*

- Add subgroup labels to simulated patients: baseline HbA1c above or below 8.5%, background
  therapy, BMI, region.
- Let the effect differ by subgroup, through `baseline_slope` or subgroup-specific effects, with
  a prior on the size of the interaction.
- Report per-subgroup assurance, the probability that a subgroup's interval excludes the overall
  effect when the true effect is homogeneous (a misleading forest plot), and power for a
  prespecified interaction test.
- Benchmark: vary `baseline_slope` from 0 upwards; check the false-inconsistency rate under a
  homogeneous effect against its closed form.

**Why baseline HbA1c first.** Enicepatide's Phase 2 effect was larger in patients starting above
8.5% (4.13 vs 2.65 points overall; see the [README](../README.md)), and baseline HbA1c is a
standard stratification factor in diabetes trials.

### Later

- **Causal ML for heterogeneity** (causal forests, meta-learners) on simulated patient-level data,
  to test whether a data-driven subgroup search would find the true modifier or a false one at
  Phase 3 sample sizes.
- **Enrichment designs**: assurance and sample size if enrolment is restricted to a high-response
  subgroup, against the cost of a narrower label.
- **Patient-level evidence**: individual-level data (for example via Vivli or YODA) would allow
  effect-modifier estimates that 9 trial summaries cannot.

## Drug interactions and background therapy

### What exists now

- **Background therapy** enters only as the insulin covariate in the meta-regression, which was
  rejected. The simulation assumes one background regimen (metformin, as in SURPASS-2).
- **Rescue medication** is a fixed additive HbA1c drop (−0.8) with no interaction with the study
  drug.

### Not modelled

- **Pharmacokinetic interactions.** Incretins delay gastric emptying, which can change absorption
  of oral drugs; tirzepatide's label warns about oral contraceptives. This is mostly settled in
  Phase 1 clinical pharmacology studies, so it belongs in the review agent's checks (does the
  protocol handle it?) rather than in the design simulation.
- **Hypoglycaemia with insulin or sulfonylureas**, a safety endpoint that depends on background
  therapy.
- **Different effects by background regimen** (metformin alone, SGLT2 inhibitors, insulin).

### Next

- Stratify simulated patients by background therapy, each stratum with its own effect,
  discontinuation rate and hypoglycaemia rate; report efficacy power and a safety summary per
  stratum. This reuses the subgroup machinery above.
- Add review-agent checks that the protocol addresses known interactions (concomitant-medication
  rules, contraception guidance, insulin dose adjustment at start).

### Order

1. Subgroup assurance with baseline HbA1c, in `design_longitudinal`, with a benchmark.
2. Background therapy as a stratum, with hypoglycaemia as a safety outcome.
3. Review-agent checks for interactions and concomitant medication.
4. Causal ML and enrichment designs.

## Future ML

StatLoop has no machine learning yet. The site selection is optimisation over a hand-specified
model, and the closest thing to ML is scoring the prior by out-of-sample prediction
(leave-one-trial-out). These would add ML while keeping the rule that every number reaching a
decision comes from validated, tested code:

1. **Prognostic covariate adjustment.** Train a model on simulated SURPASS-like patients to predict
   HbA1c under control, and use the prediction as a covariate to shrink the sample size, with type I
   error checked. This is the idea behind the EMA-qualified PROCOVA ("digital twins") method, and
   it fits directly into [design efficiency](design-efficiency.md).
2. **Learned enrolment rates.** Fit site enrolment rates from ClinicalTrials.gov history instead of
   the current assumed site model in [site selection](site-selection.md).
3. **Causal ML for subgroups.** Causal forests or meta-learners on simulated patient data, testing
   whether they find a true effect modifier, or a false one, at Phase 3 sample sizes (see
   heterogeneous effects above).

Option 1 is the most relevant: regulators already accept it, and it reuses the assurance and
type I error machinery.

## Causal inference and AI more broadly

| Area | The idea | Where it would plug into StatLoop |
|---|---|---|
| **1. AI-automated target trial emulation** | Language models turn a protocol into an emulation over EHR data: extraction, validation, analysis. TRIALSCOPE emulated 11 lung-cancer trials ([arXiv](https://arxiv.org/abs/2311.01301)); an NEJM AI editorial argues such tools can inform the design of new trials and augment them, but that unmeasured confounding is unresolved ([CAUSALab](https://hsph.harvard.edu/causalab/news/nejm-ai-editorial-publication)) | A second evidence source for the prior; the open problem is verifying the agent's choices (time zero, eligibility, confounders), which is what the policy gate does for design calls |
| **2. Validity of AI-derived variables** | A confounder or outcome extracted by an LLM can be wrong or encode post-treatment information. Recent work compares integration strategies ([PMLR 2026](https://proceedings.mlr.press/v340/liu26b.html)) and checks whether a feature is admissible for its causal role ([causal certificates](https://arxiv.org/abs/2609.17777)) | A gate rule: an extracted variable needs a declared role and an admissibility check before it enters an analysis |
| **3. Prediction-powered inference and data fusion** | Valid inference when a trial is supplemented with ML predictions or external data. In one comparison, a fusion estimator never did worse than the trial alone, while prognostic-score adjustment was up to 1.5 times worse on one benchmark ([arXiv 2610.12332](https://arxiv.org/abs/2610.12332)) | The "can a digital twin make the trial smaller?" question, answered in the [design efficiency](design-efficiency.md) framework with type I error checked |
| **4. Benchmarking and calibrating observational studies** | Score emulations against RCTs with known answers. RCT-DUPLICATE emulated 32 trials: correlation 0.82 overall, 0.93 where the design could be closely emulated ([JAMA 2023](https://jamanetwork.com/journals/jama/fullarticle/2804067)). Negative and positive controls estimate residual bias, and empirical calibration adjusts intervals by the track record | The same idea as StatLoop's leave-one-trial-out test of the prior: judge evidence by how well it predicts results it has not seen |
| **5. Conformal causal inference** | Distribution-free intervals for individual counterfactuals or effects, not only averages | Patient-level response claims in the subgroup work |
| **6. Sensitivity analysis and partial identification** | Report how strong unmeasured confounding would have to be to overturn a result, or give bounds; omitted-variable-bias bounds now work with double ML | Required for any prior built from real-world evidence |
| **7. Proximal causal inference** | Negative-control exposures and outcomes as proxies to identify effects despite unmeasured confounding | EHR-based priors, where candidate proxies are plentiful |
| **8. Transportability and generalisability** | Carry a trial result to a target population: real-world patients or another country | Formalises what [site selection](site-selection.md) approximates with a spatial model: the gap between the trial's patients and the population |
| **9. Interference and spillover** | Estimands and designs for direct, indirect and overall effects: two-stage randomisation, exposure mappings, design-based inference for cluster trials | Not central for an individually randomised diabetes trial; relevant to cluster and transmission trials |
| **10. Long-term effects from short-term data** | Surrogate indices combine short-term outcomes to predict long-term effects, with conditions for validity | Making an HbA1c-to-cardiovascular-outcomes argument rigorous |
| **11. Causal foundation models** | Transformers pretrained (often on simulated data) to output effect estimates from a dataset in context | Contested: identification still has to come from design and assumptions, and a model cannot learn past unmeasured confounding |
| **12. Policy learning and dynamic regimes** | Learning treatment rules from data (ML, offline RL) framed as decision problems | Treat-to-target dosing, linked to the optional [PK/PD module](pkpd-optional.md) |

### Most promising for StatLoop

1. **Verified agentic emulation (1 + 4).** An agent writes a target trial emulation, the gate checks
   its design choices, and a benchmark scores it against RCTs with known answers, as RCT-DUPLICATE
   did by hand. This extends StatLoop's pattern (the LLM plans, validated code computes, results are
   scored against truth) from trial design to real-world evidence.
2. **Trial augmentation in design (3).** Add prediction-powered or fusion estimators to the design
   tools and report the sample-size saving together with type I error and the worst case against
   the trial alone.
3. **Admissibility rules for AI-derived variables (2).** A natural new policy rule for the gate.
