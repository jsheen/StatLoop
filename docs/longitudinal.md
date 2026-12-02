# Longitudinal design (`design_longitudinal`)

[← Back to README](../README.md)

A visit-level simulation of the trial, analysed the way SURPASS-2 was. Each patient has:
- visits at weeks 0–24 and 40 (SURPASS-2);
- an HbA1c course that follows dose escalation (tirzepatide-like 2.5 → 15 mg; semaglutide
  0.25 → 1 mg), with Emax dose-response fitted to SURPASS-2 and SUSTAIN 7;
- a discontinuation hazard that is higher during escalation;
- rescue after two visits at or above 9.5%, calibrated to SURPASS-2's 1.3–2.8% rescue rates;
- after stopping, a drift back toward baseline. Some patients who stop leave the study, and the
  rest are retrieved dropouts.

| Estimand | Analysis |
|---|---|
| Efficacy | MMRM (unstructured covariance) on on-treatment visits before rescue |
| Treatment-regimen | ANCOVA at the primary visit, multiple imputation from retrieved dropouts |
| Treatment-regimen, sensitivity | Jump-to-reference imputation |

The MMRM uses a closed-form maximum-likelihood fit for monotone missing data, about 3 ms per
trial. Every parameter carries a label (VERIFIED, DERIVED, CALIBRATED or ASSUMED) and its
source. The tests check the MMRM against per-visit ANCOVA with complete data, its bias under
missing-at-random dropout, and the imputation methods against known answers.

## Results

`cd stats && Rscript ../benchmark/quantitative/longitudinal.R` (80 s, parallel) writes
[`benchmark/results/longitudinal.md`](../benchmark/results/longitudinal.md). At 400 per arm
under the NMA prior:

| Question | Answer |
|---|---|
| Does it agree with the endpoint-only model? | Yes: 76% / 70% probability of success (efficacy / treatment-regimen) vs 75% / 69% from `design_assurance` |
| Is type I error controlled? | Yes: 0.022 for the MMRM; 0.021 for multiple imputation in a 4,000-trial check |
| How much does early discontinuation cost? | Its timing barely matters (≤ 1 point when it is 6× more likely during escalation); its amount does (12% → 20% in the new arm cuts treatment-regimen assurance from 70% to 51%) |
| Is jump-to-reference the conservative sensitivity analysis? | No. With an active comparator, "reference" means staying on semaglutide, which beats what happens after stopping, so imputing from retrieved dropouts is the stricter analysis |
| Would a week-24 primary time point cost power? | Not under these assumptions (75% / 71% vs 76% / 70%), which would shorten the trial by 16 weeks |

The week-24 answer rests on assumed values for how fast HbA1c responds and how it drifts back
after stopping, so treat it as a lead to check.
