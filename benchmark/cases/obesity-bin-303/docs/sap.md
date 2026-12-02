# Statistical analysis plan: SYNTH-OB-303

Synthetic document for testing review tools. Drug W is hypothetical; this is not a real study.
Version 1.0. Read with the protocol synopsis (protocol_synopsis.md).

## 1. Analysis sets
- Full analysis set (FAS): all randomized participants.
- Safety set: all participants who received at least one dose, analysed as treated.

## 2. Definition of response
A participant is a responder if their body weight at week 48 is at least 5 kg below their
baseline body weight.

## 3. Sample size
With response proportions of 35% (placebo) and 50% (Drug W), a one-sided pooled z-test at
alpha 0.025 and 90% power, 170 participants per arm are needed. Because missing data are
handled within the analysis, no further inflation is applied; 340 participants in total will
be randomized.

## 4. Primary analysis
The difference in response proportions is estimated with the Cochran-Mantel-Haenszel method
stratified by the randomization factors, with a 95% confidence interval. The analysis uses
participants in the FAS with an observed week-48 body weight; participants without a
week-48 weight are excluded.

## 5. Interim analysis
An unblinded interim analysis of the primary endpoint will be performed when 50% of
participants have reached week 48. If the one-sided p-value is below 0.025, the trial may
stop early for efficacy. Otherwise the trial continues, and the final analysis is tested at
one-sided alpha 0.025.

## 6. Secondary analyses
Percent change in body weight is analysed with ANCOVA (treatment, stratification factors,
baseline weight), using multiple imputation for missing data. Secondary endpoints are tested
in a fixed sequence after the primary: percent change in body weight, then 10% response.

## 7. Safety analyses
Adverse events are summarized by treatment in the safety set.
