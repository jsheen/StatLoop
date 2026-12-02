"""The agent's tools are generated from the gate registry, so the two cannot drift apart."""

import json

from statloop.agent import main
from statloop.gate.registry import REGISTRY


def test_agent_tools_match_the_registry():
    assert [t.name for t in main.TOOLS] == list(REGISTRY)
    for t in main.TOOLS:
        p = t.to_dict()
        assert p["description"] == REGISTRY[t.name].description
        assert p["input_schema"]["properties"].keys() == REGISTRY[t.name].args.model_fields.keys()


def test_agent_tool_forwards_arguments_to_the_gate(monkeypatch):
    sent = {}
    monkeypatch.setattr(main, "_call", lambda tool, args: (sent.update(tool=tool, args=args), json.dumps({"ok": 1}))[1])
    nma = next(t for t in main.TOOLS if t.name == "nma")
    nma.call({"dataset": "e.json", "estimands": ["efficacy"], "reference": "pbo", "target": ["x", "pbo"]})
    assert sent == {"tool": "nma", "args": {"dataset": "e.json", "estimands": ["efficacy"], "reference": "pbo",
                                             "target": ["x", "pbo"]}}
