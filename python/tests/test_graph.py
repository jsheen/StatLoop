"""The LangGraph workflow: phase order, sign-off routing, and phase tool limits. No LLM."""

import json
from types import SimpleNamespace

from langgraph.types import Command

from statloop.agent import graph


def fake_run(calls):
    def run(messages, text, phase):
        calls.append((phase.name, text))
        reply = {"role": "assistant", "content": [{"type": "text", "text": f"{phase.name} done"}]}
        return [*messages, {"role": "user", "content": text}, reply], [
            {"tool": "nma", "run_id": f"r{len(calls)}", "allowed": True, "ok": True, "rule": None}]
    return run


def start(workflow, calls):
    g = graph.build_graph(workflow, run=fake_run(calls))
    config = {"configurable": {"thread_id": "t"}}
    return g, config, g.invoke({"task": "the task"}, config)


def test_memo_runs_phases_in_order_and_stops_for_each_signoff():
    calls = []
    g, config, out = start("memo", calls)
    assert out["__interrupt__"][0].value["phase"] == "prior"
    assert out["__interrupt__"][0].value["summary"] == "prior done"
    assert calls[0][1].startswith("Task: the task")
    out = g.invoke(Command(resume={"decision": "approve"}), config)
    assert out["__interrupt__"][0].value["phase"] == "design"
    out = g.invoke(Command(resume={"decision": "approve", "note": "fine"}), config)
    assert [c[0] for c in calls] == ["prior", "design", "memo"]
    assert out["memo"] == "memo done"
    assert [s["decision"] for s in out["signoffs"]] == ["approve", "approve"]


def test_revise_reruns_the_phase_with_the_note():
    calls = []
    g, config, _ = start("memo", calls)
    out = g.invoke(Command(resume={"decision": "revise", "note": "use the efficacy estimand only"}), config)
    assert out["__interrupt__"][0].value["phase"] == "prior"
    assert [c[0] for c in calls] == ["prior", "prior"]
    assert "use the efficacy estimand only" in calls[1][1]
    assert len(out["__interrupt__"][0].value["runs"]) == 2  # runs from both attempts
    g.invoke(Command(resume={"decision": "approve"}), config)
    assert "sent this phase back" not in calls[2][1]  # the note is cleared once used


def test_stop_ends_without_a_memo():
    calls = []
    g, config, _ = start("memo", calls)
    out = g.invoke(Command(resume={"decision": "stop"}), config)
    assert "memo" not in out and "__interrupt__" not in out
    assert [c[0] for c in calls] == ["prior"]


def test_review_records_findings_only_after_signoff():
    calls = []
    g, config, out = start("review", calls)
    assert [c[0] for c in calls] == ["checks"]
    assert out["__interrupt__"][0].value["phase"] == "checks"
    out = g.invoke(Command(resume={"decision": "approve", "note": "drop finding 3"}), config)
    assert [c[0] for c in calls] == ["checks", "findings", "memo"]
    assert out["memo"] == "memo done"


def test_phase_refuses_tools_outside_it_before_the_gate(monkeypatch):
    sent, requests = [], []
    replies = iter([
        SimpleNamespace(stop_reason="tool_use", content=[
            SimpleNamespace(type="tool_use", id="a", name="design_assurance", input={"n_per_arm": 300}),
            SimpleNamespace(type="tool_use", id="b", name="nma", input={"dataset": "e.json"})]),
        SimpleNamespace(stop_reason="end_turn", content=[SimpleNamespace(type="text", text="ok")]),
    ])

    def create(**kw):
        requests.append(kw)
        m = next(replies)
        m.to_param = lambda: {"role": "assistant", "content": []}
        return m

    client = SimpleNamespace(beta=SimpleNamespace(messages=SimpleNamespace(create=create)))
    monkeypatch.setattr(graph, "_client", (client, "m", {}))
    monkeypatch.setattr(graph.agent, "_call",
                        lambda tool, args: (sent.append(tool), json.dumps({"run_id": "r1", "allowed": True, "ok": True}))[1])
    prior = graph.WORKFLOWS["memo"][0]
    messages, runs = graph.run_phase([], "go", prior)
    assert sent == ["nma"]
    assert runs == [{"tool": "nma", "run_id": "r1", "allowed": True, "ok": True, "rule": None}]
    refused = messages[2]["content"][0]
    assert refused["is_error"] and "not part of the prior phase" in refused["content"]
    assert len(requests[0]["tools"]) == len(graph.agent.TOOLS)


def test_memo_phase_cannot_call_tools(monkeypatch):
    requests = []

    def create(**kw):
        requests.append(kw)
        return SimpleNamespace(stop_reason="end_turn", content=[], to_param=lambda: {"role": "assistant", "content": []})

    monkeypatch.setattr(graph, "_client", (SimpleNamespace(beta=SimpleNamespace(messages=SimpleNamespace(create=create))), "m", {}))
    graph.run_phase([], "write", graph.WORKFLOWS["memo"][2])
    assert requests[0]["tool_choice"] == {"type": "none"}
