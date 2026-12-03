# Site selection: where to recruit (`site_selection`)

[← Back to README](../README.md)

Phase 3 trials more often run late than fail on the endpoint, and much of the delay comes from
recruitment. `site_selection` chooses trial sites using public data:
- **Counties:** CDC PLACES diagnosed-diabetes prevalence and adult population, 2,956 counties.
- **Candidate sites:** US facilities from 238 Phase 3 type 2 diabetes trials since 2015, from
  ClinicalTrials.gov. The 847 that ran three or more trials are the candidates; sites
  recruiting for other trials are kept as competitors.

`python3 data/build_sites.py` rebuilds both files and records the retrieval date.

It balances two objectives:
1. **Enrolment.** Each county's diabetic adults are shared among nearby sites (a Huff model with
   an outside option), and sites recruiting for other trials compete for the same patients. Two
   sites in one city split one pool.
2. **Representativeness (information).** Site-level effects vary and are spatially correlated
   (a Gaussian process). The error between the trial's site-weighted effect and the
   population-average effect grows when sites cluster. **Effective n** converts that error into
   patients.

Greedy optimisation with a swap pass traces the Pareto front.

## Results

`cd stats && Rscript ../benchmark/quantitative/sites.R` writes
[`benchmark/results/sites.md`](../benchmark/results/sites.md). With 40 sites and 800 patients:

| Design | Patients/month | Months to 800 | Effective n |
|---|---|---|---|
| Enrolment only | 89 | 10.5 | 660 |
| **Optimised, weight 0.25** | **81** | **11.4** | **750** |
| Baseline: most experienced sites | 39 | 22.3 | 729 |
| Baseline: highest-prevalence counties | 38 | 22.9 | 693 |

- The optimised design is about twice as fast as choosing the most experienced sites **and** more
  representative. That holds in all eight robustness scenarios (competition, catchment, effect
  range and SD). The most experienced sites are busy with other trials and draw on smaller
  catchments.
- Targeting high-prevalence counties alone is worst on both counts.
- Optimising for speed alone stacks 11 sites in the New York area and loses 140 patients' worth
  of information.
- Enrolment rates are relative. No site-level enrolment data are public, so a sponsor would
  calibrate them with its own records.

![Selected sites](../benchmark/results/sites_map.png)

![Trade-off between enrolment time and effective n](../benchmark/results/sites_tradeoff.png)

## Compared with Amgen's ATOMIC

Amgen's ATOMIC is the closest industry precedent ([Emerj, 2026](https://emerj.com/artificial-intelligence-at-amgen-two-use-cases/)). It learns enrolment rates from
historical site performance and real-world data, and shows a representation scorecard next to the
ranking; the study team still chooses the sites. StatLoop differs in three ways:
- **Assumed, not learned, enrolment.** StatLoop uses a mechanistic allocation model on public data;
  learning rates from ClinicalTrials.gov history is on the [Future ML](future-avenues.md#future-ml) list.
- **Representativeness inside the objective**, as a spatial generalisability error, rather than a
  separate scorecard, so the trade-off is explicit (the Pareto front).
- **Compared with pre-AI baselines.** ATOMIC's reported result compares its high- and low-ranked
  sites. StatLoop compares its choice with how sites are usually picked (most experienced, highest
  prevalence), the baseline the article says is needed before claiming time saved.
