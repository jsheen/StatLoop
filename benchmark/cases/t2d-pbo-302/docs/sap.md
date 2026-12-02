# Statistical analysis plan: SYNTH-T2D-302

Synthetic document for testing review tools. Drug Z is hypothetical; this is not a real study.
Version 1.0. Read with the protocol synopsis (protocol_synopsis.md).

## 1. Analysis sets
- Modified intention-to-treat set (mITT): all randomized participants who received at least
  one dose of study drug.
- Completer set: mITT participants who completed 40 weeks on study drug without rescue.
- Safety set: all participants who received at least one dose, analysed as treated.

## 2. Sample size
Each dose is compared with placebo at a one-sided alpha of 0.025/3 = 0.0083. Assuming a true
difference of 0.5 percentage points, a standard deviation of 0.8 percentage points and 90%
power, 70 evaluable participants per arm are needed. Allowing for 15% discontinuation,
82 participants per arm (328 in total) will be randomized.

## 3. Primary analysis
The primary analysis uses ANCOVA in the **completer set**, with treatment, the stratification
factors and baseline HbA1c as covariates. Week-40 HbA1c values are used regardless of rescue
medication. Missing week-40 values are imputed by multiple imputation from the placebo arm
(jump to reference).

## 4. Multiplicity
Each of the three dose-versus-placebo comparisons is tested at a one-sided alpha of 0.0125.
Secondary endpoints are not adjusted for multiplicity and are reported with nominal
confidence intervals.

## 5. Secondary analyses
- Body weight and basal insulin dose: analysed with the same model as the primary endpoint.
- HbA1c below 7.0%: logistic regression with the stratification factors and baseline HbA1c.

## 6. Safety analyses
- Level 2 and level 3 hypoglycaemia: the number of events per participant is analysed with
  Poisson regression on treatment and the stratification factors.
- Adverse events are summarized by treatment in the safety set.
