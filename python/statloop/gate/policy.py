"""Policy rules checked before any tool call runs. Each rule returns a reason when it blocks.

The rules are plain functions over the call and the session's history, so they can be
tested without a network, a model or the stats service.
"""

from dataclasses import dataclass, field
from pathlib import Path

from pydantic import ValidationError

from .registry import (REGISTRY, Args, DesignAssuranceArgs, DesignLongitudinalArgs, NmaArgs, ReadDocumentArgs,
                       SiteSelectionArgs, SubmitFindingArgs)

# Tools whose result includes a null scenario (type I error), for rule 5.
NULL_SCENARIO_TOOLS = {"exact_type1_error", "design_assurance", "design_longitudinal"}


@dataclass
class Session:
    """What a session has run so far, for successful calls only: run_id -> tool name, and
    run_id -> result (kept in memory so later calls can cite earlier results)."""

    runs: dict[str, str] = field(default_factory=dict)
    results: dict[str, dict] = field(default_factory=dict)

    def has_run(self, *tools: str) -> bool:
        return any(t in self.runs.values() for t in tools)


@dataclass(frozen=True)
class Decision:
    allowed: bool
    rule: str
    reason: str = ""
    args: Args | None = None


def allow(args: Args) -> Decision:
    return Decision(True, "all", args=args)


def block(rule: str, reason: str) -> Decision:
    return Decision(False, rule, reason)


def decide(tool: str, raw_args: dict, session: Session, docs_root: Path) -> Decision:
    # Rule 1: only registry tools.
    spec = REGISTRY.get(tool)
    if spec is None:
        return block("registry_only", f"'{tool}' is not a registry tool; allowed: {sorted(REGISTRY)}")

    # Rule 2: arguments must match the tool's schema exactly.
    try:
        args = spec.args.model_validate(raw_args)
    except ValidationError as e:
        return block("valid_args", f"invalid arguments for {tool}: {e.errors(include_url=False)}")

    # Rule 3: documents (and evidence files) are read only from the documents folder.
    paths = ([args.path] if isinstance(args, ReadDocumentArgs) else [args.dataset] if isinstance(args, NmaArgs)
             else [args.counties_dataset, args.sites_dataset] if isinstance(args, SiteSelectionArgs) else [])
    for rel in paths:
        root = docs_root.resolve()
        target = (root / rel).resolve()
        if not target.is_relative_to(root):
            return block("documents_confined", "path escapes the documents folder")
        if not target.is_file():
            return block("documents_confined", f"no such document: {rel}")
        if not isinstance(args, ReadDocumentArgs) and target.suffix.lower() != ".json":
            return block("documents_confined", "a dataset must be a .json file")

    # Rule 6: evidence synthesis does not pool different estimands unless the agent says why.
    if isinstance(args, NmaArgs) and len(set(args.estimands)) > 1:
        if not args.allow_mixed_estimands or not (args.mixing_rationale or "").strip():
            return block("estimand_consistent",
                         "pooling efficacy and treatment-regimen estimates answers no single question; "
                         "use one estimand, or set allow_mixed_estimands with a mixing_rationale")

    # Rule 7: a prior must come from evidence synthesis run in this session.
    if isinstance(args, (DesignAssuranceArgs, DesignLongitudinalArgs)):
        if (args.true_effect is None) == (args.prior_run_id is None):
            return block("prior_provenance", "give exactly one of true_effect (power) or prior_run_id (assurance)")
        if args.prior_run_id is not None and session.runs.get(args.prior_run_id) != "nma":
            return block("prior_provenance",
                         f"prior_run_id {args.prior_run_id!r} is not a successful nma run in this session")

    # Rule 4: a finding needs a citation and a check that ran in this session.
    if isinstance(args, SubmitFindingArgs):
        if not args.citation.strip():
            return block("finding_needs_evidence", "a finding needs a citation")
        if not args.check_run_ids:
            return block("finding_needs_evidence", "a finding needs at least one supporting check")
        unknown = [r for r in args.check_run_ids if r not in session.runs]
        if unknown:
            return block("finding_needs_evidence", f"unknown or failed check runs: {unknown}")
        # Rule 5: null scenario first. A power finding must rest on a type I error check.
        if args.category == "power" and not session.has_run(*NULL_SCENARIO_TOOLS):
            return block("null_scenario_first",
                         "run a null-scenario check (exact_type1_error or design_assurance) before "
                         "reporting a power or sample-size finding")

    return allow(args)
