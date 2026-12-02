# Statistical analysis plan: SYNTH-T2D-301

Synthetic document for testing review tools. Drug Y is hypothetical; this is not a real study.
Version 1.0. This SAP should be read with the protocol synopsis (protocol_synopsis.md).

## 1. Objectives and estimands
The objectives and estimands are those of protocol section 5. The primary hypothesis is
tested first for non-inferiority and then for superiority of Drug Y against semaglutide 1 mg.

## 2. Analysis sets
- Full analysis set (FAS): all randomized participants, analysed as randomized.
- Per-protocol set (PPS): FAS participants without important protocol deviations who
  completed 40 weeks on study drug. The PPS is used for a supportive non-inferiority analysis.
- Safety set: all participants who received at least one dose, analysed as treated.
- CGM set: FAS participants in the CGM substudy with at least 70% sensor wear in the
  relevant 14-day window.

## 3. Sample size
The sample size is based on the non-inferiority test of the primary endpoint. With a
non-inferiority margin of 0.3 percentage points, a standard deviation of 1.1 percentage
points, a one-sided alpha of 0.025, 90% power, and no true difference between treatments,
283 evaluable participants per arm are required. To allow for participants without
evaluable data, 300 participants per arm (600 in total) will be randomized.

## 4. Primary analysis
The primary analysis uses a mixed model for repeated measures (MMRM) on the FAS, with
treatment, visit, treatment-by-visit, stratification factors and baseline HbA1c as
covariates, and an unstructured covariance matrix. The analysis uses data collected while
participants were on study drug and before any rescue medication; values after
discontinuation of study drug or initiation of rescue are set to missing and assumed missing
at random.

Drug Y is declared non-inferior if the upper bound of the two-sided 95% confidence interval
for the difference in means (Drug Y minus semaglutide) at week 40 is below 0.4 percentage
points. If non-inferiority is shown, superiority is declared if the upper bound is below 0.

## 5. Multiplicity
The familywise type I error rate is controlled at one-sided 0.025 for the primary and key
secondary hypotheses using a fixed sequence:
1. H1: HbA1c non-inferiority.
2. H2: HbA1c superiority.

If H1 and H2 are both rejected, the two key secondary hypotheses, H3 (body weight
superiority) and H4 (time-in-range superiority), are each tested at one-sided alpha 0.025.

## 6. Key secondary analyses
Body weight change is analysed with the same model as the primary endpoint.

Time in range (TIR) at week 40 is analysed with ANCOVA, adjusting for baseline TIR and the
stratification factors, in all randomized participants. With 300 participants per arm, the
trial has more than 90% power to detect a difference of 5 percentage points in TIR,
assuming a standard deviation of 15 percentage points and a two-sided alpha of 0.05.

## 7. Missing data and sensitivity analyses
- Tipping-point analysis for the primary endpoint: missing values in the Drug Y arm are
  shifted by increasing amounts until the non-inferiority conclusion changes.
- Supportive non-inferiority analysis in the PPS.
- Multiple imputation using retrieved dropouts (participants who discontinued study drug
  but completed the week-40 visit), imputing within arm.

## 8. Other secondary and safety analyses
- HbA1c below 7.0%: logistic regression adjusted for the stratification factors and
  baseline HbA1c, with missing values imputed by multiple imputation.
- Level 2 and level 3 hypoglycaemia: negative binomial regression of event counts with
  log exposure time as an offset.
- Adverse events are summarized by treatment in the safety set.

## 9. Interim analyses
None.
