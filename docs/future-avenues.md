# Future avenues: heterogeneous effects and drug interactions

[← Back to README](../README.md)

What StatLoop does and does not yet model about effects that differ between patients, and about
other drugs patients take. Nothing on this page is implemented unless it says so.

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

## Order

1. Subgroup assurance with baseline HbA1c, in `design_longitudinal`, with a benchmark.
2. Background therapy as a stratum, with hypoglycaemia as a safety outcome.
3. Review-agent checks for interactions and concomitant medication.
4. Causal ML and enrichment designs.
