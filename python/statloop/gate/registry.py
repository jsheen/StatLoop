"""Registry of the only tools an agent may call. Anything not listed here is blocked."""

from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator


class Args(BaseModel):
    model_config = ConfigDict(extra="forbid")


class TwoPropSampleSizeArgs(Args):
    p0: float = Field(gt=0, lt=1, description="Control response rate")
    p1: float = Field(gt=0, lt=1, description="Treatment response rate")
    alpha: float = Field(0.025, gt=0, lt=0.5, description="One-sided alpha")
    power: float = Field(0.8, gt=0, lt=1)


class ExactType1ErrorArgs(Args):
    n: int = Field(ge=1, le=2000, description="Sample size per arm")
    alpha: float = Field(0.025, gt=0, lt=0.5, description="One-sided nominal alpha")
    p: float | None = Field(None, gt=0, lt=1, description="Common null response rate")


class NiSampleSizeArgs(Args):
    margin: float = Field(ge=0, le=5, description="Non-inferiority margin (0 for superiority), outcome units")
    sd: float = Field(gt=0, le=50, description="Standard deviation of the outcome")
    true_diff: float = Field(0, ge=-10, le=10, description="Assumed true difference, new - control (lower is better)")
    alpha: float = Field(0.025, gt=0, lt=0.5, description="One-sided alpha")
    power: float = Field(0.9, gt=0, lt=1)
    dropout: float = Field(0, ge=0, lt=0.9, description="Fraction without an evaluable outcome")
    ratio: float = Field(1, gt=0, le=4, description="Allocation ratio new:control")
    stated_n_per_arm: int | None = Field(None, ge=1, le=100000,
                                         description="Randomized n per arm stated in the document, to compare")


Estimand = Literal["efficacy", "treatment_regimen"]


class NmaArgs(Args):
    dataset: str = Field(min_length=1, description="Evidence file (JSON) relative to the documents folder")
    estimands: list[Estimand] = Field(min_length=1, max_length=2, description="Which estimands to include")
    reference: str = Field(min_length=1, description="Reference treatment, e.g. placebo")
    target: list[str] = Field(min_length=2, max_length=2,
                              description='[treatment, comparator], e.g. ["tirzepatide_15mg", "semaglutide_1mg"]')
    tau_prior_sd: float = Field(0.2, gt=0, le=2, description="Half-normal prior SD for heterogeneity")
    allow_mixed_estimands: bool = False
    mixing_rationale: str | None = Field(None, description="Why pooling different estimands is acceptable")


Hypothesis = Literal["hba1c_ni", "hba1c_sup", "weight_sup", "tir_sup"]


class DesignAssuranceArgs(Args):
    n_per_arm: int = Field(ge=20, le=5000)
    margin: float = Field(0.3, ge=0, le=1, description="HbA1c non-inferiority margin (percentage points)")
    alpha: float = Field(0.025, gt=0, lt=0.5, description="One-sided alpha")
    true_effect: float | None = Field(None, ge=-3, le=3,
                                      description="Fixed efficacy-estimand HbA1c effect, new - control (power)")
    prior_run_id: str | None = Field(None, description="run_id of an nma call; its predictive is the prior (assurance)")
    prior_weight: float = Field(0.8, ge=0, le=1, description="Weight on the informative prior (robust mixture)")
    vague_mean: float = Field(0, ge=-3, le=3)
    vague_sd: float = Field(1, gt=0, le=5)
    hierarchy: list[Hypothesis] = Field(["hba1c_ni", "hba1c_sup", "weight_sup", "tir_sup"],
                                        min_length=1, max_length=4, description="Fixed testing sequence")
    sd_hba1c: float | None = Field(None, gt=0, le=5)
    hba1c_control: float | None = Field(None, ge=-5, le=2, description="Control-arm on-treatment HbA1c change")
    p_disc: list[float] | None = Field(None, min_length=2, max_length=2,
                                       description="P(discontinue study drug), [control, new]")
    p_rescue: list[float] | None = Field(None, min_length=2, max_length=2,
                                         description="P(rescue | on drug), [control, new]")
    p_missing_given_disc: float | None = Field(None, ge=0, le=1)
    retain: float | None = Field(None, ge=0, le=1, description="Share of effect kept after discontinuing")
    rescue_hba1c: float | None = Field(None, ge=-3, le=0)
    weight_control: float | None = Field(None, ge=-30, le=10)
    weight_effect: float | None = Field(None, ge=-20, le=10, description="Weight effect, new - control (kg)")
    sd_weight: float | None = Field(None, gt=0, le=30)
    tir_control: float | None = Field(None, ge=-50, le=80)
    tir_effect: float | None = Field(None, ge=-50, le=50, description="Time-in-range effect (percentage points)")
    sd_tir: float | None = Field(None, gt=0, le=60)
    rescue_tir: float | None = Field(None, ge=0, le=50)
    cgm_fraction: float | None = Field(None, gt=0, le=1, description="Share of patients wearing CGM")
    rho_hba1c_weight: float | None = Field(None, ge=-0.95, le=0.95)
    rho_hba1c_tir: float | None = Field(None, ge=-0.95, le=0.95)
    n_sim: int = Field(2000, ge=200, le=20000)
    seed: int = Field(1, ge=1)


class GraphCheckArgs(Args):
    hypotheses: list[str] = Field(min_length=1, max_length=8)
    weights: list[float] = Field(min_length=1, max_length=8, description="Initial alpha weights")
    transitions: list[list[float]] = Field(min_length=1, max_length=8, description="k x k transition matrix")
    alpha: float = Field(0.025, gt=0, lt=0.5, description="One-sided familywise alpha")
    n_sim: int = Field(10000, ge=1000, le=50000)


class DesignLongitudinalArgs(Args):
    n_per_arm: int = Field(ge=20, le=5000)
    margin: float = Field(0.3, ge=0, le=1)
    alpha: float = Field(0.025, gt=0, lt=0.5)
    true_effect: float | None = Field(None, ge=-3, le=3,
                                      description="On-treatment HbA1c difference at effect_week, new - control (power)")
    prior_run_id: str | None = Field(None, description="run_id of an nma call; its predictive is the prior (assurance)")
    prior_weight: float = Field(0.8, ge=0, le=1)
    primary_week: int = Field(40, ge=1, le=104, description="Analysis visit; must be one of the visits")
    effect_week: int = Field(40, ge=1, le=104, description="Week at which true_effect / the prior is defined")
    n_imputations: int = Field(10, ge=2, le=100)
    n_sim: int = Field(500, ge=50, le=5000)
    visits: list[int] | None = Field(None, min_length=3, max_length=20, description="Visit weeks, starting at 0")
    control_change: float | None = Field(None, ge=-5, le=1)
    p_disc: list[float] | None = Field(None, min_length=2, max_length=2, description="[control, new] by the last visit")
    escalation_hazard_ratio: float | None = Field(None, gt=0, le=20)
    p_leave: float | None = Field(None, ge=0, le=1, description="Share of discontinuers who leave the study")
    tau_on: float | None = Field(None, gt=0, le=52)
    tau_off: float | None = Field(None, gt=0, le=104)
    sd_change: float | None = Field(None, gt=0, le=5)
    baseline_slope: float | None = Field(None, ge=-1, le=1)
    rescue_threshold: float | None = Field(None, ge=6, le=14)
    rescue_effect: float | None = Field(None, ge=-3, le=0)


class SiteSelectionArgs(Args):
    counties_dataset: str = Field("sites/us_counties_diabetes.json", min_length=1,
                                  description="County prevalence file (JSON) relative to the documents folder")
    sites_dataset: str = Field("sites/t2d_sites.json", min_length=1,
                               description="Candidate trial sites file (JSON) relative to the documents folder")
    n_sites: int = Field(40, ge=2, le=300)
    target_n: int = Field(800, ge=10, le=20000, description="Total patients to randomise")
    weights: list[float] = Field([0, 0.25, 0.5, 1], min_length=1, max_length=8,
                                 description="Weights on representativeness (0 = enrolment only, 1 = representativeness only)")
    min_trials: int = Field(3, ge=3, le=50, description="Candidate sites must have run this many T2D Phase 3 trials (the site file keeps 3+)")
    catchment_km: float = Field(50, ge=1, le=1000)
    competition_weight: float = Field(1, ge=0, le=10)
    effect_range_km: float = Field(500, ge=1, le=10000)
    effect_sd: float = Field(0.1, gt=0, le=2, description="SD of site-level treatment-effect deviations (HbA1c points)")
    n_sim: int = Field(1000, ge=200, le=10000)

    @field_validator("weights")
    @classmethod
    def _weights(cls, v):
        if any(w < 0 or w > 1 for w in v):
            raise ValueError("weights must lie in [0, 1]")
        return v


class ListDocumentsArgs(Args):
    pass


class ReadDocumentArgs(Args):
    path: str = Field(min_length=1, description="Path relative to the documents folder")


class SubmitFindingArgs(Args):
    severity: Literal["critical", "major", "minor"]
    category: Literal["consistency", "power", "multiplicity", "estimand", "evidence", "causal", "other"]
    claim: str = Field(min_length=1)
    citation: str = Field(description="Document, page and sentence the finding rests on")
    check_run_ids: list[str] = Field(description="Run IDs of the checks that support the finding")


@dataclass(frozen=True)
class ToolSpec:
    name: str
    args: type[Args]
    kind: Literal["stats", "builtin"]
    description: str


REGISTRY: dict[str, ToolSpec] = {
    t.name: t
    for t in [
        ToolSpec("two_prop_sample_size", TwoPropSampleSizeArgs, "stats",
                 "Per-arm sample size for two proportions (one-sided pooled z-test); returns the exact and "
                 "rounded-up n."),
        ToolSpec("exact_type1_error", ExactType1ErrorArgs, "stats",
                 "Exact type I error of the pooled z-test with n per arm, by enumerating all outcomes: the "
                 "value at p (if given) and the maximum over all null rates (a null scenario)."),
        ToolSpec("ni_sample_size", NiSampleSizeArgs, "stats",
                 "Per-arm sample size for non-inferiority (or superiority with margin 0) of means where "
                 "lower is better (e.g. HbA1c), with dropout inflation; says whether a stated n suffices."),
        ToolSpec("nma", NmaArgs, "stats",
                 "Bayesian network meta-analysis of an evidence file: posterior of the target contrast, "
                 "its predictive distribution in a new trial (usable as a prior via prior_run_id), "
                 "heterogeneity and a direct-versus-indirect check."),
        ToolSpec("design_assurance", DesignAssuranceArgs, "stats",
                 "Simulate a two-arm T2D trial (new vs active control) under the efficacy and "
                 "treatment-regimen estimands, for HbA1c, weight and CGM time in range. Give true_effect "
                 "for power or prior_run_id (an nma run) for assurance; always reports type I error at "
                 "the non-inferiority boundary."),
        ToolSpec("graph_check", GraphCheckArgs, "stats",
                 "Check a graphical multiple-testing procedure (Bretz et al. 2009): whether its structure "
                 "guarantees FWER control, and its simulated worst-case FWER."),
        ToolSpec("design_longitudinal", DesignLongitudinalArgs, "stats",
                 "Visit-level simulation with dose escalation, time-dependent discontinuation, rescue and "
                 "retrieved dropouts; MMRM (efficacy) and MI / jump-to-reference (treatment-regimen), with "
                 "type I error at each estimand's margin."),
        ToolSpec("site_selection", SiteSelectionArgs, "stats",
                 "Choose trial sites trading enrolment speed against representativeness of the diabetic "
                 "population (public county and trial-site data); returns the Pareto front and baselines."),
        ToolSpec("list_documents", ListDocumentsArgs, "builtin",
                 "List the protocol and SAP documents available for review."),
        ToolSpec("read_document", ReadDocumentArgs, "builtin",
                 "Read one document under review (read-only), by a path from list_documents."),
        ToolSpec("submit_finding", SubmitFindingArgs, "builtin",
                 "Record one review finding for the statistician; needs a citation and the run IDs of the "
                 "checks that support it. Do not report things that are correct."),
    ]
}
