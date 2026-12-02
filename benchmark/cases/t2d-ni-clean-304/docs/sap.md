# Statistical analysis plan: SYNTH-T2D-304

Synthetic document for testing review tools. Drug Y is hypothetical; this is not a real study.
Version 1.0. This SAP should be read with the protocol synopsis (protocol_synopsis.md).

## 1. Objectives and estimands
The objectives and estimands are those of protocol section 5. The primary hypothesis is
tested first for non-inferiority and then for superiority of Drug Y against semaglutide 1 mg.
The primary analysis targets the treatment-regimen estimand; the efficacy estimand is
supplementary.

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
283 evaluable participants per arm are required. Allowing for the 20% of participants
expected to discontinue study drug or lack a week-40 value, 354 participants per arm
(708 in total) will be randomized.

## 4. Primary analysis (treatment-regimen estimand)
All week-40 HbA1c values in the FAS are used, whether or not study drug was stopped or rescue
medication started. Missing week-40 values are imputed by multiple imputation using retrieved
dropouts (participants who discontinued study drug but completed the week-40 visit), within
arm. Each imputed data set is analysed with ANCOVA (treatment, stratification factors and
baseline HbA1c), and results are combined with Rubin's rules.

Drug Y is declared non-inferior if the upper bound of the two-sided 95% confidence interval
for the difference in means (Drug Y minus semaglutide) at week 40 is below 0.3 percentage
points. If non-inferiority is shown, superiority is declared if the upper bound is below 0.

## 5. Supplementary analysis (efficacy estimand)
A mixed model for repeated measures uses data collected while participants were on study drug
and before rescue medication, assuming missing at random.

## 6. Multiplicity
The familywise type I error rate is controlled at one-sided 0.025 for the primary and key
secondary hypotheses with a graphical procedure:
1. H1: HbA1c non-inferiority, with the full alpha.
2. H2: HbA1c superiority, tested only if H1 is rejected, with the full alpha.
3. If H2 is rejected, H3 (body weight superiority) and H4 (time-in-range superiority) each
   receive half of the alpha (one-sided 0.0125). If either is rejected, its alpha passes to
   the other.

## 7. Key secondary analyses
Body weight change is analysed with the same methods as the primary endpoint.

Time in range (TIR) at week 40 is analysed with ANCOVA, adjusting for baseline TIR and the
stratification factors, in the CGM set. The substudy enrols about 177 participants per arm.
Without intercurrent events, this gives about 81% power to detect a difference of 5 percentage
points in TIR (standard deviation 15) at one-sided 0.0125.

Because H4 is tested only after H1 and H2, and discontinuation and rescue dilute the
treatment-regimen effect, the probability of rejecting H4 in the full sequence is lower. A
simulation with a true efficacy-estimand HbA1c difference of -0.3 percentage points, a weight
difference of -3 kg, a TIR difference of 5 points, discontinuation of 10% (semaglutide) and
12% (Drug Y), rescue of 3% and 2%, 50% of discontinuers missing, and 30% of effect retained
after discontinuation gives a probability of about 0.44 of reaching H4 in a simple fixed
sequence H1, H2, H3, H4. TIR is a key secondary endpoint for supportive evidence, and the
trial is not sized for it.

## 8. Missing data and sensitivity analyses
- Tipping-point analysis for the primary endpoint: missing values in the Drug Y arm are
  shifted by increasing amounts until the non-inferiority conclusion changes.
- Supportive non-inferiority analysis in the PPS.

## 9. Other secondary and safety analyses
- HbA1c below 7.0%: logistic regression adjusted for the stratification factors and
  baseline HbA1c, with missing values imputed by multiple imputation.
- Level 2 and level 3 hypoglycaemia: negative binomial regression of event counts with
  log exposure time as an offset.
- Adverse events are summarized by treatment in the safety set.

## 10. Interim analyses
None.
