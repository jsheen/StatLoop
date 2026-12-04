"""The five-agent interference audit as a LangGraph StateGraph: the module's entry point.

The agents, prompts and backends are in pipeline.py. Each stage is a node, the state carries every
finished stage's output, and finished stages are reused from the run directory, so --run-dir
resumes a run.

  START -> 01_interference -> 02_research -> 03_cards -> 04_critique -> 05_plans -> 06_summary -> report -> END

Usage:
  uv run --project python --extra agent python -m statloop.interference.graph data/interference/mk1406_anchor.md
  ... --run-dir runs/interference/20261118-1200   # resume (finished stages are skipped)
  ... --ideas my_ideas.md                         # add your own ideas
  uv run --project python --extra agent python -m statloop.interference.graph --draw   # print the graph as Mermaid
"""

from __future__ import annotations

import operator
import sys
from pathlib import Path
from typing import Annotated, Callable, TypedDict

import anthropic
from langgraph.graph import END, START, StateGraph

from .pipeline import STAGES, SUMMARY_STAGE, Stage, build_report, parse_args, run_stage, setup


class AuditState(TypedDict, total=False):
    description: str
    ideas: str | None
    outputs: Annotated[dict[str, str], operator.or_]  # stage key -> Markdown; each node merges in its own
    summary: str
    report_path: str


def build_graph(backend: str = "claude-code", client: anthropic.Anthropic | None = None,
                run_dir: Path = Path("runs/unused")):
    """Compile the audit graph. The backend, client, and run directory are bound into the nodes."""

    def stage_node(stage: Stage) -> Callable[[AuditState], AuditState]:
        def node(state: AuditState) -> AuditState:
            text = run_stage(stage, backend, client, run_dir, state["description"],
                             state.get("outputs", {}), state.get("ideas"))
            return {"outputs": {stage.key: text}}
        return node

    def summary_node(state: AuditState) -> AuditState:
        summary = run_stage(SUMMARY_STAGE, backend, client, run_dir, state["description"],
                            state.get("outputs", {}), state.get("ideas"), cite_sources=False)
        return {"summary": summary}

    def report_node(state: AuditState) -> AuditState:
        path = run_dir / "report.md"
        path.write_text(build_report(state["summary"], state.get("ideas")))
        return {"report_path": str(path)}

    g = StateGraph(AuditState)
    previous = START
    for stage in STAGES:
        g.add_node(stage.key, stage_node(stage))
        g.add_edge(previous, stage.key)
        previous = stage.key
    g.add_node(SUMMARY_STAGE.key, summary_node)
    g.add_node("report", report_node)
    g.add_edge(previous, SUMMARY_STAGE.key)
    g.add_edge(SUMMARY_STAGE.key, "report")
    g.add_edge("report", END)
    return g.compile()


def main() -> None:
    if "--draw" in sys.argv[1:]:
        print(build_graph().get_graph().draw_mermaid())
        return
    backend, client, run_dir, description, ideas = setup(parse_args(__doc__))
    final = build_graph(backend, client, run_dir).invoke({"description": description, "ideas": ideas, "outputs": {}})
    print(f"Done. Report: {final['report_path']}", file=sys.stderr)


if __name__ == "__main__":
    main()
