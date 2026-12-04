"""Phased workflows as a LangGraph graph, with statistician sign-off between phases.

The graph only orders the work. Each phase is a Claude tool loop, and every tool call still
goes through the policy gate, which enforces the rules; the graph adds nothing the gate
relies on. After a phase that needs sign-off, the graph stops (a LangGraph interrupt) until
the statistician approves it, sends it back with a note, or stops the run.

    memo:    prior -> sign-off -> design -> sign-off -> memo
    review:  checks -> sign-off -> findings -> memo

    python -m statloop.agent.graph memo "Write a design memo for the new incretin vs semaglutide 1 mg"
    python -m statloop.agent.graph review "Review t2d/protocol_synopsis.md and t2d/sap.md"
    python -m statloop.agent.graph memo --mermaid      # print the graph as a Mermaid diagram
"""

import json
import sys
from dataclasses import dataclass
from typing import Callable, TypedDict

from langgraph.checkpoint.memory import InMemorySaver
from langgraph.graph import END, START, StateGraph
from langgraph.types import Command, interrupt

from statloop.agent import main as agent

DOCS = ("list_documents", "read_document")
STATS = ("two_prop_sample_size", "exact_type1_error", "ni_sample_size", "nma", "design_assurance",
         "design_longitudinal", "graph_check", "site_selection")
MAX_TURNS = 40  # model calls per phase


@dataclass(frozen=True)
class Phase:
    name: str
    instruction: str
    tools: tuple[str, ...]  # the tools this phase may call; the gate still checks each call
    signoff: bool = True


WORKFLOWS: dict[str, tuple[Phase, ...]] = {
    "memo": (
        Phase("prior",
              "Phase 1 of 3: the prior. Run nma on the evidence file under a single estimand, unless "
              "you justify mixing. Report the predictive mean and SD for a new trial, heterogeneity "
              "warnings, the direct-versus-indirect check, and the nma run_id. Do not run design tools "
              "yet: the statistician signs off the prior first.",
              DOCS + ("nma",)),
        Phase("design",
              "Phase 2 of 3: the design. Use the prior the statistician approved (prior_run_id = its "
              "nma run_id). Run design_assurance for candidate sample sizes and report assurance under "
              "both estimands, by prior component, and the type I error at the margin. Use "
              "design_longitudinal for dropout, rescue or missing-data questions, and site_selection if "
              "the task asks about sites. List every assumption and its run_id. Do not write the memo yet.",
              DOCS + STATS),
        Phase("memo",
              "Phase 3 of 3: write the design memo from the approved phases. Give each recommendation "
              "with its evidence (run IDs), every assumption, what would change the recommendation, and "
              "the statistician's notes from sign-off.",
              (), signoff=False),
    ),
    "review": (
        Phase("checks",
              "Phase 1 of 3: the checks. Read every document and run the checks: recompute stated sample "
              "sizes, check the multiplicity graph, and quantify consequences with design_assurance. Then "
              "list each problem you would report, with severity, citation and supporting run IDs. Do not "
              "call submit_finding yet: the statistician signs off the list first.",
              DOCS + STATS),
        Phase("findings",
              "Phase 2 of 3: record with submit_finding each finding the statistician approved, as amended "
              "by their notes, and none they rejected.",
              ("submit_finding",), signoff=False),
        Phase("memo",
              "Phase 3 of 3: finish with a short memo: each recorded finding with its severity and evidence.",
              (), signoff=False),
    ),
}


class Declined(Exception):
    """The model declined the request (stop_reason "refusal")."""


class State(TypedDict, total=False):
    task: str
    messages: list[dict]          # the Claude conversation, carried across phases
    note: str | None              # the statistician's note when a phase is sent back
    runs: dict[str, list[dict]]   # gate calls per phase: tool, run_id, allowed, ok, rule
    signoffs: list[dict]          # phase, decision, note
    memo: str


def last_text(messages: list[dict]) -> str:
    content = messages[-1]["content"] if messages else ""
    if isinstance(content, str):
        return content
    return "".join(b.get("text", "") for b in content if b.get("type") == "text")


_client = None


def run_phase(messages: list[dict], text: str, phase: Phase) -> tuple[list[dict], list[dict]]:
    """Run one phase: Claude calls tools through the gate until it answers.

    Returns the extended conversation and the gate calls made. Every tool definition is sent
    in every phase (so the history stays valid and the prompt cache holds); a tool outside the
    phase is refused here, before it reaches the gate."""
    global _client
    _client = _client or agent.make_client()
    client, model, extra = _client
    messages = [*messages, {"role": "user", "content": text}]
    runs: list[dict] = []
    for _ in range(MAX_TURNS):
        msg = client.beta.messages.create(
            model=model, max_tokens=16000, thinking={"type": "adaptive"}, output_config={"effort": "high"},
            system=agent.SYSTEM, tools=[t.to_dict() for t in agent.TOOLS],
            tool_choice={"type": "auto"} if phase.tools else {"type": "none"},
            messages=messages, **extra)
        messages.append(msg.to_param())
        if msg.stop_reason == "refusal":
            raise Declined(str(msg.stop_details))
        if msg.stop_reason != "tool_use":
            return messages, runs
        results = []
        for b in msg.content:
            if b.type != "tool_use":
                continue
            if b.name not in phase.tools:
                results.append({"type": "tool_result", "tool_use_id": b.id, "is_error": True,
                                "content": f"{b.name} is not part of the {phase.name} phase. "
                                           f"Available: {', '.join(phase.tools) or 'none'}."})
                continue
            out = agent._call(b.name, b.input)
            r = json.loads(out)
            runs.append({"tool": b.name, "run_id": r.get("run_id"), "allowed": r.get("allowed"),
                         "ok": r.get("ok"), "rule": r.get("rule")})
            results.append({"type": "tool_result", "tool_use_id": b.id, "content": out})
        messages.append({"role": "user", "content": results})
    raise RuntimeError(f"{phase.name}: no answer after {MAX_TURNS} model calls")


RunPhase = Callable[[list[dict], str, Phase], tuple[list[dict], list[dict]]]


def _work(phase: Phase, run: RunPhase, first: bool, last: bool):
    def node(state: State) -> dict:
        text = (f"Task: {state['task']}\n\n" if first else "") + phase.instruction
        if state.get("note"):
            text += f"\n\nThe statistician sent this phase back with this note: {state['note']}"
        messages, runs = run(state.get("messages", []), text, phase)
        update = {"messages": messages, "note": None,
                  "runs": {**state.get("runs", {}), phase.name: state.get("runs", {}).get(phase.name, []) + runs}}
        if last:
            update["memo"] = last_text(messages)
        return update
    return node


def _signoff(phase: Phase, nxt: str):
    def node(state: State) -> Command:
        answer = interrupt({"phase": phase.name, "summary": last_text(state["messages"]),
                            "runs": state.get("runs", {}).get(phase.name, [])})
        decision, note = answer.get("decision"), (answer.get("note") or "").strip() or None
        if decision not in ("approve", "revise", "stop"):
            raise ValueError(f"sign-off decision must be approve, revise or stop, not {decision!r}")
        if decision == "revise" and not note:
            raise ValueError("sending a phase back needs a note saying what to change")
        signoffs = [*state.get("signoffs", []), {"phase": phase.name, "decision": decision, "note": note}]
        goto = {"approve": nxt, "revise": phase.name, "stop": END}[decision]
        return Command(goto=goto, update={"signoffs": signoffs, "note": note if decision == "revise" else None})
    return node


def build_graph(workflow: str, run: RunPhase = run_phase, checkpointer=None):
    phases = WORKFLOWS[workflow]
    g = StateGraph(State)
    g.add_edge(START, phases[0].name)
    for i, p in enumerate(phases):
        nxt = phases[i + 1].name if i + 1 < len(phases) else END
        g.add_node(p.name, _work(p, run, first=i == 0, last=nxt == END))
        if p.signoff:
            g.add_node(f"signoff_{p.name}", _signoff(p, nxt), destinations=(nxt, p.name, END))
            g.add_edge(p.name, f"signoff_{p.name}")
        else:
            g.add_edge(p.name, nxt)
    return g.compile(checkpointer=checkpointer or InMemorySaver())


def ask(request: dict) -> dict:
    """Show a phase to the statistician on the terminal and read their decision."""
    print(f"\n=== Sign-off: {request['phase']} ===\n\n{request['summary']}\n")
    for r in request["runs"]:
        status = "ok" if r["ok"] else f"blocked ({r['rule']})" if r["allowed"] is False else "error"
        print(f"  {r['run_id']}  {r['tool']}  {status}")
    while True:
        d = input("\n[a]pprove, [r]evise with a note, or [s]top? ").strip().lower()[:1]
        if d == "a":
            return {"decision": "approve", "note": input("Note for the record (optional): ")}
        if d == "r":
            note = input("What should change? ").strip()
            if note:
                return {"decision": "revise", "note": note}
        if d == "s":
            return {"decision": "stop"}


def main(argv: list[str]) -> int:
    if not argv or argv[0] not in WORKFLOWS:
        print(f"usage: python -m statloop.agent.graph {{{','.join(WORKFLOWS)}}} TASK | --mermaid", file=sys.stderr)
        return 2
    graph = build_graph(argv[0])
    if argv[1:] == ["--mermaid"]:
        print(graph.get_graph().draw_mermaid())
        return 0
    config = {"configurable": {"thread_id": agent.SESSION_ID}}
    try:
        out = graph.invoke({"task": " ".join(argv[1:]) or "Review the documents under review."}, config)
        while out.get("__interrupt__"):
            out = graph.invoke(Command(resume=ask(out["__interrupt__"][0].value)), config)
    except Declined as e:
        print(f"Request declined: {e}", file=sys.stderr)
        return 1
    print(f"\nsession {agent.SESSION_ID}")
    for s in out.get("signoffs", []):
        print(f"  sign-off {s['phase']}: {s['decision']}" + (f" ({s['note']})" if s["note"] else ""))
    if "memo" not in out:
        print("Stopped before the memo.")
        return 1
    print(f"\n{out['memo']}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
