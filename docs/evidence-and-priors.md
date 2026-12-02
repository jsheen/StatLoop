# Evidence and priors

[← Back to README](../README.md)

## Evidence (`data/docs/evidence/incretin_hba1c.json`)

The file holds 25 HbA1c treatment differences from nine trials:
- SUSTAIN 1, 4, 5 and 7
- SURPASS-1, -2, -4, -5 and J-mono

Each row records its estimand, duration, background therapy, CI level (some are
multiplicity-adjusted 97.5% CIs), baseline HbA1c, source, and the place in the paper the number
came from. Every number was checked against the paper's text or abstract. `estimand_basis`
records how each trial's estimand was confirmed.

SURPASS-2 reports the treatment-regimen estimand, and SURPASS-5 reports both estimands. The
other trials report efficacy (on treatment, without rescue). Rule 6 makes the choice explicit.
When estimands are mixed, each study contributes one estimand (the first one listed), and the R
code refuses a study that reports the same comparison twice.

| Network | Tirzepatide 15 mg vs semaglutide 1 mg |
|---|---|
| Efficacy estimand (8 trials) | −0.37 (posterior SD 0.15, τ ≈ 0.15) |
| Treatment-regimen where available, with a rationale | −0.40; direct −0.45 and indirect −0.45 agree |

## Does the prior predict trials it hasn't seen?

`cd stats && Rscript ../benchmark/quantitative/run.R` (about 2 minutes) writes
[`benchmark/results/quantitative.md`](../benchmark/results/quantitative.md), which also contains
the [design-efficiency results](design-efficiency.md). Each trial is left out in turn, and its 18
contrasts are predicted from the rest:

| Predictor | Mean log predictive score (higher is better) |
|---|---|
| **NMA (random effects)** | **−0.59** |
| Fixed effect (no heterogeneity) | −1.38 |
| Vague prior | −1.93 |

- 89% of 95% predictive intervals cover the held-out result.
- The misses are SURPASS-5, which added tirzepatide to titrated insulin. Its placebo arm
  improved as well, so the placebo-adjusted effects are smaller. That is a transitivity
  violation the validation found by itself.

## Do effect modifiers help?

Common-interaction meta-regression, scored by the same leave-one-trial-out test:

| Model | Coverage of 95% intervals | Log score |
|---|---|---|
| **No covariate** | **89%** | **−0.59** |
| + background insulin | 72% | −0.76 |
| + baseline HbA1c | 72% | −0.85 |

Both covariates make predictions worse, so neither enters the prior. SURPASS-5 and SUSTAIN 5
both add drug to basal insulin and both have high baselines, but their misses go in opposite
directions. What sets SURPASS-5 apart is insulin titrated to target in both arms, a feature no
other trial shares.

**A decision for the statistician.** Dropping SURPASS-5 moves the prior from N(−0.37, 0.22²) to
N(−0.49, 0.16²), and the probability of success at 400 per arm from 69% to 83%. Whether a
titrated-insulin trial is relevant to the planned population is a clinical judgement, so the
report shows both and the primary analysis keeps all trials.
