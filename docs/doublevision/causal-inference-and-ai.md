# Causal inference and AI: a landscape

[← Back to the DoubleVision module](../doublevision.md)

Part of the [DoubleVision module](../doublevision.md). Each row says where the area would plug into
[StatLoop](../../README.md), the test bench for these ideas. Several overlap the threads in
[`bridging-biology-and-trials.md`](bridging-biology-and-trials.md): trial emulation (Thread E),
prognostic twins (Threads B and D) and world models (Thread C).

| Area | The idea | Where it would plug into StatLoop |
|---|---|---|
| **1. AI-automated target trial emulation** | Language models turn a protocol into an emulation over EHR data: extraction, validation, analysis. TRIALSCOPE emulated 11 lung-cancer trials ([arXiv](https://arxiv.org/abs/2311.01301)); an NEJM AI editorial argues such tools can inform the design of new trials and augment them, but that unmeasured confounding is unresolved ([CAUSALab](https://hsph.harvard.edu/causalab/news/nejm-ai-editorial-publication)) | A second evidence source for the prior; the open problem is verifying the agent's choices (time zero, eligibility, confounders), which is what the policy gate does for design calls |
| **2. Validity of AI-derived variables** | A confounder or outcome extracted by an LLM can be wrong or encode post-treatment information. Recent work compares integration strategies ([PMLR 2026](https://proceedings.mlr.press/v340/liu26b.html)) and checks whether a feature is admissible for its causal role ([causal certificates](https://arxiv.org/abs/2609.17777)) | A gate rule: an extracted variable needs a declared role and an admissibility check before it enters an analysis |
| **3. Prediction-powered inference and data fusion** | Valid inference when a trial is supplemented with ML predictions or external data. In one comparison, a fusion estimator never did worse than the trial alone, while prognostic-score adjustment was up to 1.5 times worse on one benchmark ([arXiv 2610.12332](https://arxiv.org/abs/2610.12332)) | The "can a digital twin make the trial smaller?" question, answered in the [design efficiency](../design-efficiency.md) framework with type I error checked |
| **4. Benchmarking and calibrating observational studies** | Score emulations against RCTs with known answers. RCT-DUPLICATE emulated 32 trials: correlation 0.82 overall, 0.93 where the design could be closely emulated ([JAMA 2023](https://jamanetwork.com/journals/jama/fullarticle/2804067)). Negative and positive controls estimate residual bias, and empirical calibration adjusts intervals by the track record | The same idea as StatLoop's leave-one-trial-out test of the prior: judge evidence by how well it predicts results it has not seen |
| **5. Conformal causal inference** | Distribution-free intervals for individual counterfactuals or effects, not only averages | Patient-level response claims in the subgroup work |
| **6. Sensitivity analysis and partial identification** | Report how strong unmeasured confounding would have to be to overturn a result, or give bounds; omitted-variable-bias bounds now work with double ML | Required for any prior built from real-world evidence |
| **7. Proximal causal inference** | Negative-control exposures and outcomes as proxies to identify effects despite unmeasured confounding | EHR-based priors, where candidate proxies are plentiful |
| **8. Transportability and generalisability** | Carry a trial result to a target population: real-world patients or another country | Formalises what [site selection](../site-selection.md) approximates with a spatial model: the gap between the trial's patients and the population |
| **9. Interference and spillover** | Estimands and designs for direct, indirect and overall effects: two-stage randomisation, exposure mappings, design-based inference for cluster trials | Not central for an individually randomised diabetes trial; relevant to cluster and transmission trials. The optional [interference audit](../interference-optional.md) screens for it |
| **10. Long-term effects from short-term data** | Surrogate indices combine short-term outcomes to predict long-term effects, with conditions for validity | Making an HbA1c-to-cardiovascular-outcomes argument rigorous |
| **11. Causal foundation models** | Transformers pretrained (often on simulated data) to output effect estimates from a dataset in context | Contested: identification still has to come from design and assumptions, and a model cannot learn past unmeasured confounding |
| **12. Policy learning and dynamic regimes** | Learning treatment rules from data (ML, offline RL) framed as decision problems | Treat-to-target dosing, linked to the optional [PK/PD module](../pkpd-optional.md) |

### Most promising

1. **Verified agentic emulation (1 + 4).** An agent writes a target trial emulation, the gate checks
   its design choices, and a benchmark scores it against RCTs with known answers, as RCT-DUPLICATE
   did by hand. This extends StatLoop's pattern (the LLM plans, validated code computes, results are
   scored against truth) from trial design to real-world evidence.
2. **Trial augmentation in design (3).** Add prediction-powered or fusion estimators to the design
   tools and report the sample-size saving together with type I error and the worst case against
   the trial alone.
3. **Admissibility rules for AI-derived variables (2).** A natural new policy rule for the gate.
