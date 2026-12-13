# Future avenues

[← Back to README](../README.md)

Nothing on this page is implemented unless it says so: heterogeneous effects, drug interactions,
future ML, trial design as a high-dimensional search, an engineering backlog, and a pointer to the wider causal inference agenda.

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

Enrichment designs restricted to a high-response subgroup, and patient-level data (for example
via Vivli or YODA) for effect-modifier estimates that trial summaries cannot give. Causal ML is
under Future ML below.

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

**Order:** subgroup assurance with baseline HbA1c, then background therapy as a stratum, then
review-agent checks for interactions.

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

## Trial design is itself a high-dimensional problem

The patient state in a clinical world model is high-dimensional
([DoubleVision, thread C](doublevision/bridging-biology-and-trials.md)), and so is the design
space. A Phase 3 design is many choices made together: sample size and allocation ratio, the
population (inclusion criteria, enrichment, stratification factors), the endpoints and estimand,
the analysis model and how intercurrent events are handled, sites and countries, visit schedule
and duration, interim analyses and adaptation rules, and multiplicity control. These choices
interact. Enrichment changes both the effect size and how fast sites enrol; the estimand changes
which discontinuations hurt; sites change who enrols and so the effect being estimated.

StatLoop searches the space one or two axes at a time, with the rest held fixed:

| Where | Axes searched | Held fixed |
|---|---|---|
| [Design efficiency](design-efficiency.md) | Sample size, against probability of success | Population, endpoint, analysis, sites |
| [Longitudinal design](longitudinal.md) | Estimand and analysis, discontinuation, primary time point (week 24 vs 40) | Sample size (400 per arm), population, sites |
| [Site selection](site-selection.md) | Which sites, trading enrolment speed against representativeness | Sample size, effect size |

So each result is optimal only along its own slice. A joint search would need one objective over
the whole design (for example, expected value of the decision, with probability of success, cost,
time and representativeness as terms) and a way to search it when each evaluation is a
simulation: Bayesian optimisation or a surrogate model over the simulator, with type I error
checked at the chosen design and not only along the path. Not planned yet; the first step would be
to couple sample size and site selection, since enrolment time already depends on both.

We could also save the traces of these searches: every design evaluated, which axes were varied
and which held fixed, and the simulated operating characteristics. The audit log already records
each run, but not in a form built for analysis. Pooled across studies, the traces would support a
meta-analysis of the design space itself: which axes move probability of success the most, where
results are flat (so effort there is wasted), and which interactions matter enough to search
jointly. That would show where to put effort, both in each new design and in which coupled
searches to build first.

## Engineering backlog

- PDF input for the documents under review
- More seeded-defect documents, and real public SAPs, for the review benchmark
- Weight and time-in-range evidence files, for per-endpoint priors
- A pharmaverse base image to match Roche's stack (`ghcr.io/pharmaverse/docker_pharmaverse`;
  amd64 only, several GB)

## Causal inference and AI more broadly

The wider landscape (AI-automated trial emulation, data fusion, sensitivity analysis,
transportability and more, with where each would plug into StatLoop) is research agenda, kept in the
[DoubleVision module](doublevision/causal-inference-and-ai.md).
