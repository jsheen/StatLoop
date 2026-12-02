"""Policy rules checked before any tool call runs. Each rule returns a reason when it blocks.

The rules are plain functions over the call and the session's history, so they can be
tested without a network, a model or the stats service.
"""

from dataclasses import dataclass, field
from pathlib import Path

from pydantic import ValidationError

from .registry import REGISTRY, Args, ReadDocumentArgs, SubmitFindingArgs


@dataclass
class Session:
    """What a session has run so far: run_id -> tool name, for successful calls only."""

    runs: dict[str, str] = field(default_factory=dict)

    def has_run(self, tool: str) -> bool:
        return tool in self.runs.values()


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

    # Rule 3: documents are read only from the documents folder.
    if isinstance(args, ReadDocumentArgs):
        root = docs_root.resolve()
        target = (root / args.path).resolve()
        if not target.is_relative_to(root):
            return block("documents_confined", "path escapes the documents folder")
        if not target.is_file():
            return block("documents_confined", f"no such document: {args.path}")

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
        if args.category == "power" and not session.has_run("exact_type1_error"):
            return block("null_scenario_first",
                         "run exact_type1_error before reporting a power or sample-size finding")

    return allow(args)
