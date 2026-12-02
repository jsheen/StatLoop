"""Registry of the only tools an agent may call. Anything not listed here is blocked."""

from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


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


class ListDocumentsArgs(Args):
    pass


class ReadDocumentArgs(Args):
    path: str = Field(min_length=1, description="Path relative to the documents folder")


class SubmitFindingArgs(Args):
    severity: Literal["critical", "major", "minor"]
    category: Literal["consistency", "power", "multiplicity", "estimand", "causal", "other"]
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
                 "Per-arm sample size for two proportions (one-sided pooled z-test)."),
        ToolSpec("exact_type1_error", ExactType1ErrorArgs, "stats",
                 "Exact type I error of the pooled z-test by enumeration (null scenario)."),
        ToolSpec("list_documents", ListDocumentsArgs, "builtin",
                 "List the protocol and SAP documents under review."),
        ToolSpec("read_document", ReadDocumentArgs, "builtin",
                 "Read a document under review (read-only)."),
        ToolSpec("submit_finding", SubmitFindingArgs, "builtin",
                 "Record a review finding; needs a citation and at least one supporting check."),
    ]
}
