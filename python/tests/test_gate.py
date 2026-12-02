import json

import httpx
import pytest
from fastapi.testclient import TestClient

from statloop.gate.app import create_app


def fake_stats(request: httpx.Request) -> httpx.Response:
    body = json.loads(request.content)
    if request.url.path == "/two_prop_sample_size":
        return httpx.Response(200, json={"n_per_arm": 163, "n_per_arm_exact": 162.33, "label": "EXACT"})
    if request.url.path == "/exact_type1_error":
        return httpx.Response(200, json={"n_per_arm": body["n"], "sup_alpha": 0.0262, "label": "EXACT"})
    return httpx.Response(404, json={"error": "unknown"})


@pytest.fixture
def env(tmp_path):
    docs = tmp_path / "docs"
    docs.mkdir()
    (docs / "sap.md").write_text("Primary endpoint: response at week 12.")
    (tmp_path / "secret.txt").write_text("outside")
    audit = tmp_path / "audit.jsonl"
    stats = httpx.Client(transport=httpx.MockTransport(fake_stats), base_url="http://stats")
    client = TestClient(create_app(docs_root=docs, audit_path=audit, stats_client=stats))
    return client, audit


def call(client, tool, args=None, session="s1"):
    return client.post("/call", json={"session_id": session, "tool": tool, "args": args or {}}).json()


def test_unknown_tool_is_blocked(env):
    client, _ = env
    r = call(client, "run_python", {"code": "import os"})
    assert r["allowed"] is False and r["rule"] == "registry_only"


def test_extra_or_invalid_args_are_blocked(env):
    client, _ = env
    assert call(client, "two_prop_sample_size", {"p0": 0.3, "p1": 0.45, "shell": "x"})["rule"] == "valid_args"
    assert call(client, "two_prop_sample_size", {"p0": 1.3, "p1": 0.45})["rule"] == "valid_args"


def test_stats_tool_is_forwarded(env):
    client, _ = env
    r = call(client, "two_prop_sample_size", {"p0": 0.3, "p1": 0.45})
    assert r["ok"] and r["result"]["n_per_arm"] == 163


def test_documents_are_confined(env):
    client, _ = env
    assert call(client, "read_document", {"path": "../secret.txt"})["rule"] == "documents_confined"
    r = call(client, "read_document", {"path": "sap.md"})
    assert r["ok"] and "week 12" in r["result"]["text"]
    assert call(client, "list_documents")["result"]["documents"] == ["sap.md"]


def test_finding_needs_a_check_from_this_session(env):
    client, _ = env
    finding = {"severity": "major", "category": "consistency", "claim": "Timepoints differ",
               "citation": "SAP p.4", "check_run_ids": ["nope"]}
    assert call(client, "submit_finding", finding)["rule"] == "finding_needs_evidence"
    run = call(client, "read_document", {"path": "sap.md"})["run_id"]
    other_session = call(client, "submit_finding", {**finding, "check_run_ids": [run]}, session="s2")
    assert other_session["rule"] == "finding_needs_evidence"
    assert call(client, "submit_finding", {**finding, "check_run_ids": [run]})["ok"]


def test_power_finding_needs_null_scenario_first(env):
    client, _ = env
    n_run = call(client, "two_prop_sample_size", {"p0": 0.3, "p1": 0.45})["run_id"]
    finding = {"severity": "major", "category": "power", "claim": "Stated n is too small",
               "citation": "Protocol p.12", "check_run_ids": [n_run]}
    assert call(client, "submit_finding", finding)["rule"] == "null_scenario_first"
    a_run = call(client, "exact_type1_error", {"n": 163})["run_id"]
    assert call(client, "submit_finding", {**finding, "check_run_ids": [n_run, a_run]})["ok"]


def test_every_call_is_audited_without_document_text(env):
    client, audit = env
    call(client, "read_document", {"path": "sap.md"})
    call(client, "run_python")
    records = [json.loads(l) for l in audit.read_text().splitlines()]
    assert [r["decision"] for r in records] == ["allowed", "blocked"]
    assert all({"run_id", "image", "args_sha256", "ts"} <= r.keys() for r in records)
    assert "week 12" not in audit.read_text()
