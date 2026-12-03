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
    if request.url.path == "/site_selection":
        assert "county" not in body["counties"][0] and "example_trials" not in body["sites"][0]
        assert "counties_dataset" not in body
        return httpx.Response(200, json={"n_candidates": len(body["sites"]), "label": "ESTIMATED"})
    if request.url.path == "/nma":
        return httpx.Response(200, json={"n_contrasts": len(body["contrasts"]), "label": "EXACT",
                                         "predictive_new_trial": {"mean": -0.58, "sd": 0.40}})
    if request.url.path in ("/design_assurance", "/design_longitudinal"):
        return httpx.Response(200, json={"received": body, "label": "ESTIMATED"})
    return httpx.Response(404, json={"error": "unknown"})


@pytest.fixture
def env(tmp_path):
    docs = tmp_path / "docs"
    docs.mkdir()
    (docs / "sap.md").write_text("Primary endpoint: response at week 12.")
    (docs / "evidence.json").write_text(json.dumps({"contrasts": [
        {"study": "A", "treatment": "x", "comparator": "pbo", "estimate": -1, "ci_low": -1.2, "ci_high": -0.8,
         "estimand": "efficacy", "source": "paper A"},
        {"study": "B", "treatment": "y", "comparator": "x", "estimate": -0.2, "ci_low": -0.3, "ci_high": -0.1,
         "estimand": "treatment_regimen", "source": "paper B"}]}))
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
    assert call(client, "list_documents")["result"]["documents"] == ["evidence.json", "sap.md"]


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


NMA = {"dataset": "evidence.json", "reference": "pbo", "target": ["y", "pbo"]}


def test_nma_loads_the_evidence_file_and_filters_by_estimand(env):
    client, audit = env
    r = call(client, "nma", {**NMA, "estimands": ["efficacy"]})
    assert r["ok"] and r["result"]["n_contrasts"] == 1
    prov = r["result"]["provenance"]
    assert prov["studies"] == ["A"] and len(prov["dataset_sha256"]) == 64
    assert json.loads(audit.read_text().splitlines()[-1])["provenance"]["dataset"] == "evidence.json"


def test_nma_dataset_is_confined(env):
    client, _ = env
    assert call(client, "nma", {**NMA, "dataset": "../secret.txt", "estimands": ["efficacy"]})["rule"] == "documents_confined"
    assert call(client, "nma", {**NMA, "dataset": "sap.md", "estimands": ["efficacy"]})["rule"] == "documents_confined"


def test_mixing_estimands_needs_a_rationale(env):
    client, _ = env
    both = {**NMA, "estimands": ["efficacy", "treatment_regimen"]}
    assert call(client, "nma", both)["rule"] == "estimand_consistent"
    assert call(client, "nma", {**both, "allow_mixed_estimands": True})["rule"] == "estimand_consistent"
    r = call(client, "nma", {**both, "allow_mixed_estimands": True,
                             "mixing_rationale": "the two estimands differed by under 0.1 points in trial B"})
    assert r["ok"] and r["result"]["n_contrasts"] == 2


def test_prior_must_come_from_an_nma_run_in_this_session(env):
    client, _ = env
    assert call(client, "design_assurance", {"n_per_arm": 300})["rule"] == "prior_provenance"
    assert call(client, "design_assurance", {"n_per_arm": 300, "prior_run_id": "made-up"})["rule"] == "prior_provenance"
    doc_run = call(client, "read_document", {"path": "sap.md"})["run_id"]
    assert call(client, "design_assurance", {"n_per_arm": 300, "prior_run_id": doc_run})["rule"] == "prior_provenance"
    nma_run = call(client, "nma", {**NMA, "estimands": ["efficacy"]})["run_id"]
    other = call(client, "design_assurance", {"n_per_arm": 300, "prior_run_id": nma_run}, session="s2")
    assert other["rule"] == "prior_provenance"
    r = call(client, "design_assurance", {"n_per_arm": 300, "prior_run_id": nma_run})
    sent = r["result"]["received"]
    assert sent["prior_mean"] == -0.58 and sent["prior_sd"] == 0.40 and "prior_run_id" not in sent
    assert r["result"]["provenance"]["prior_from_run"] == nma_run


def test_fixed_effect_design_is_power_and_counts_as_a_null_scenario(env):
    client, _ = env
    d = call(client, "design_assurance", {"n_per_arm": 300, "true_effect": -0.2})
    assert d["ok"] and "prior_mean" not in d["result"]["received"]
    both = call(client, "design_assurance", {"n_per_arm": 300, "true_effect": -0.2, "prior_run_id": "x"})
    assert both["rule"] == "prior_provenance"
    finding = {"severity": "major", "category": "power", "claim": "Dropout inflation missing",
               "citation": "SAP 4.1", "check_run_ids": [d["run_id"]]}
    assert call(client, "submit_finding", finding)["ok"]


def test_mixed_estimands_keep_one_row_per_study_in_the_order_listed(env, tmp_path):
    client, _ = env
    rows = [{"study": "T", "treatment": "x", "comparator": "pbo", "estimate": e, "ci_low": e - 0.2,
             "ci_high": e + 0.2, "estimand": est} for e, est in [(-1.6, "efficacy"), (-1.4, "treatment_regimen")]]
    (tmp_path / "docs" / "both.json").write_text(json.dumps({"contrasts": rows}))
    args = {"dataset": "both.json", "reference": "pbo", "target": ["x", "pbo"], "allow_mixed_estimands": True,
            "mixing_rationale": "test"}
    r = call(client, "nma", {**args, "estimands": ["treatment_regimen", "efficacy"]})
    assert r["ok"] and r["result"]["n_contrasts"] == 1
    assert r["result"]["provenance"]["n_contrasts"] == 1


def test_site_selection_loads_both_datasets_from_the_documents_folder(env, tmp_path):
    client, _ = env
    sites = tmp_path / "docs" / "sites"
    sites.mkdir()
    (sites / "c.json").write_text(json.dumps({"provenance": {"source": "test"}, "counties": [
        {"lat": 40, "lon": -100, "adults": 1000, "diabetes_prev": 0.1, "state": "KS", "county": "drop me"}]}))
    (sites / "s.json").write_text(json.dumps({"sites": [
        {"site_id": "S1", "lat": 40, "lon": -100, "n_trials": 3, "n_recruiting": 0, "example_trials": ["x"]}]}))
    ok = call(client, "site_selection", {"counties_dataset": "sites/c.json", "sites_dataset": "sites/s.json", "n_sites": 2})
    assert ok["allowed"] and ok["result"]["provenance"]["counties_sha256"]
    assert call(client, "site_selection", {"counties_dataset": "../secret.txt", "sites_dataset": "sites/s.json"})["rule"] \
        == "documents_confined"
    assert call(client, "site_selection", {"counties_dataset": "sap.md", "sites_dataset": "sites/s.json"})["rule"] \
        == "documents_confined"
    assert call(client, "site_selection", {"weights": [1.5]})["rule"] == "valid_args"


def test_design_longitudinal_needs_a_logged_prior_and_counts_as_a_null_scenario(env):
    client, _ = env
    assert call(client, "design_longitudinal", {"n_per_arm": 300})["rule"] == "prior_provenance"
    assert call(client, "design_longitudinal", {"n_per_arm": 300, "prior_run_id": "nope"})["rule"] == "prior_provenance"
    nma = call(client, "nma", {"dataset": "evidence.json", "estimands": ["efficacy"], "reference": "pbo", "target": ["x", "pbo"]})
    r = call(client, "design_longitudinal", {"n_per_arm": 300, "prior_run_id": nma["run_id"], "p_leave": 0.3})
    assert r["allowed"] and r["result"]["provenance"]["prior_mean"] == -0.58
    assert call(client, "design_longitudinal", {"n_per_arm": 300, "true_effect": -0.3, "p_leave": 2})["rule"] == "valid_args"


def test_audit_chain_detects_tampering(tmp_path):
    from statloop.gate.audit import AuditLog, verify
    p = tmp_path / "audit.jsonl"
    log = AuditLog(p, "img")
    for i in range(3):
        log.append({"run": i})
    AuditLog(p, "img").append({"run": 3})  # a restarted gate continues the chain
    assert verify(p) is None
    lines = p.read_text().splitlines()
    lines[1] = lines[1].replace('"run": 1', '"run": 9')
    p.write_text("\n".join(lines) + "\n")
    assert verify(p) == 3
