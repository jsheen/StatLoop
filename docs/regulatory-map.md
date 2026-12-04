# Regulatory map: what the statistical guidances ask, and what checks it

[← Back to README](../README.md)

[GxP and HIPAA](compliance.md) covers system-level expectations (validation, audit trail,
signatures). This page covers the *content* of the statistical guidances: for each requirement,
how industry checks it today, what StatLoop's gate checks, and the gap. StatLoop makes no
compliance claim. Guidance status was checked on 2026-12-04.

Each requirement falls into one of three groups:

- **Machine:** a gate rule can check it from the tool calls alone.
- **Structured SAP:** checkable once the protocol and SAP are machine-readable (CDISC
  [USDM](https://www.cdisc.org/ddf) for the study definition, [ARS](https://www.cdisc.org/standards/foundational/analysis-results-standard)
  for the analyses). Linking the two is still being worked out in 2026.
- **Human:** a judgement. The gate can only require an attributable sign-off, which StatLoop does
  not have yet.

## The map

| Requirement | Source (status) | How industry checks it | StatLoop today | Group and gap |
|---|---|---|---|---|
| Type I error controlled | [ICH E9](https://www.ich.org/page/efficacy-guidelines) (1998) | Independent statistician; simulation report for complex designs | **Rule 5**: no power finding before a null-scenario run; design tools always simulate at the margin | Machine: **done** |
| Multiplicity strategy prespecified, familywise error controlled | [FDA Multiple Endpoints](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/multiple-endpoints-clinical-trials) (final, Oct 2022) | Review of the SAP's testing procedure | `graph_check` exists, but no rule requires it | Machine: **candidate rule**: a finding on several endpoints needs a passed `graph_check` |
| Estimands not mixed in evidence synthesis | [ICH E9(R1)](https://www.ich.org/page/efficacy-guidelines) (2019) | Rarely checked explicitly | **Rule 6** | Machine: **done** |
| Each estimand states all five attributes | ICH E9(R1) | Prose in the protocol; review | Not checked | Structured SAP: refuse an estimand missing population, variable, intercurrent-event strategy, summary measure or treatment |
| Sensitivity analyses for missing data and intercurrent events | ICH E9(R1); [NRC report](https://nap.nationalacademies.org/catalog/12955) (2010) | Review | `design_longitudinal` runs MMRM, multiple imputation and jump-to-reference; no rule requires a sensitivity run | Machine: **candidate rule**: a primary-efficacy finding needs a sensitivity run |
| Informative prior justified; operating characteristics simulated | [FDA Bayesian methodology](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/use-bayesian-methodology-clinical-trials-drug-and-biological-products) (draft, Jan 2026) | Review of the prior's derivation and simulations | **Rule 7**: prior only from a logged `nma` run, copied by the gate; type I error reported | Machine: **done**. Gap: prior–data conflict and discounting are not checked |
| Non-inferiority margin justified from historical trials (M1, M2) | [FDA non-inferiority](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/non-inferiority-clinical-trials) (final, 2016) | Review of the margin's derivation | `margin` is a free argument (default 0.3) | Machine: **candidate rule, the strongest**: a margin must come from a logged synthesis of placebo-controlled trials, as rule 7 does for priors |
| Covariate adjustment prespecified, with valid standard errors | [FDA covariate adjustment](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/adjusting-covariates-randomized-clinical-trials-drugs-and-biological-products) (final, May 2023) | Review | Not modelled | Not applicable yet; needed for prognostic covariates ([future avenues](future-avenues.md#future-ml)) |
| Adaptive design: adaptations prespecified, error rates under adaptation | [FDA adaptive designs](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/adaptive-design-clinical-trials-drugs-and-biologics-guidance-industry) (final, 2019); [ICH E20](https://www.ema.europa.eu/system/files/documents/scientific-guideline/ich-e20-guideline-adaptive-designs-clinical-trials_step-2b_en.pdf) (draft since June 2025; final sign-off [slipped past Oct 2026](https://database.ich.org/sites/default/files/ICH53_E20_EWG_Workplan_2026_0812.pdf)) | Simulation report, reviewed | No adaptive tool | Gap: no adaptive designs |
| Consistency across regions | [ICH E17](https://www.ich.org/page/efficacy-guidelines) (2017) | Review | `site_selection` is US-only | Gap |
| Enrolment plan for underrepresented populations | FDORA (2022); [Diversity Action Plans](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/diversity-action-plans-improve-enrollment-participants-underrepresented-populations-clinical-studies) (draft, June 2024; final not issued; status unsettled since the draft was taken down in [January 2025](https://www.crowell.com/en/insights/client-alerts/after-trump-executive-orders-fda-removes-diversity-guidance-from-website)) | Sponsor plan, reviewed | `site_selection` reports representativeness (effective n) | Partly machine; targets are a human choice |
| Analyses run match the SAP | ICH E9; [ICH E6(R3)](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/e6r3-good-clinical-practice-gcp) (final; FDA published Sept 2025) | Double programming against the specification | Not checked | Structured SAP: the gate compares calls with the SAP's analysis list |
| Results traceable to their source | ICH E6(R3) (ALCOA+) | Audit trails; QC | **Rule 4**; hash-chained audit log | Machine: **done**. Gap: who made a call is not recorded ([compliance](compliance.md)) |
| Key decisions signed and attributable | 21 CFR Part 11 | Electronic signatures | Sign-off is a workflow step, not a signed record | Human: gap |
| AI output credible for its context of use | [FDA AI credibility framework](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/considerations-use-artificial-intelligence-support-regulatory-decision-making-drug-and-biological) (draft, Jan 2025) | New; sponsor-specific | The LLM never computes a number that reaches a decision | Partly done. Gap: model version drift; the review benchmark has not been run |
| Margin, endpoints and population clinically justified | ICH E9; [ICH E10](https://www.ich.org/page/efficacy-guidelines) | Clinical and statistical judgement | Not checked | Human |

## Summary

| Group | Count | Requirements |
|---|---|---|
| Machine, done | 4 | type I error, estimand pooling, prior provenance, traceability |
| Machine, candidate rule | 3 | **non-inferiority margin provenance**, multiplicity, sensitivity analyses |
| Structured SAP | 2 | five-attribute estimands, analyses match the SAP |
| Gaps in scope | 3 | covariate adjustment, adaptive designs, regional consistency |
| Partly machine | 2 | enrolment representativeness, AI credibility |
| Human | 2 | signed sign-off, clinical justification |

The three candidate rules need no new statistics: each reuses a tool StatLoop already has.
**Margin provenance comes first.** The worked case is a non-inferiority comparison with
semaglutide, and the margin is the one design input the agent can still type freely.

## Next steps

1. **Margin provenance rule:** a non-inferiority margin from a logged synthesis of
   placebo-controlled trials (M1, M2), copied by the gate.
2. **Multiplicity and sensitivity rules:** require a passed `graph_check` and a sensitivity run.
3. **Machine-readable protocol and SAP:** digitise the protocol into a structured study
   definition (USDM), with a citation for every field; then check that the analyses run match the
   SAP, and cross-document consistency with Z3.
4. **A Dafny-verified checker** for multiplicity graphs.
5. **Signed sign-off:** a reviewer app (teal) that records an attributable approval for each phase.
