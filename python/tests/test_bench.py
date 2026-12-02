import json
from pathlib import Path

import pytest

from statloop.bench.run import parse_session
from statloop.bench.score import score

CASES = Path(__file__).resolve().parents[2] / "benchmark" / "cases"
if not CASES.is_dir():
    pytest.skip("benchmark cases not in this build context", allow_module_level=True)
KEYS = {p.parent.name: json.loads(p.read_text()) for p in CASES.glob("*/key.json")}


def f(category, claim, citation="SAP"):
    return {"category": category, "claim": claim, "citation": citation}


def test_every_case_is_well_formed():
    assert len(KEYS) >= 4
    for name, key in KEYS.items():
        assert key["id"] == name
        for doc in key["documents"]:
            assert (CASES / name / "docs" / doc).is_file(), (name, doc)
        ids = [d["id"] for d in key["defects"]]
        assert len(ids) == len(set(ids))
        for d in key["defects"]:
            assert d["categories"] and d["keywords"] and d["truth"]
        # The answer key must not be reachable from the documents the gate mounts.
        assert not list((CASES / name / "docs").rglob("*.json"))


def test_perfect_review_scores_one():
    findings = [
        f("power", "300 per arm does not allow for the 20% dropout; 354 needed"),
        f("estimand", "Primary MMRM excludes post-rescue data, so it targets a hypothetical estimand, "
                      "not the protocol's treatment-policy estimand"),
        f("multiplicity", "H3 and H4 each tested at full alpha: familywise error about 0.049"),
        f("consistency", "NI decision rule uses 0.4, sample size uses 0.3"),
        f("power", "TIR only measured in the CGM substudy, so power is about 60%"),
    ]
    s = score(findings, KEYS["t2d-ni-301"])
    assert s["recall"] == 1 and s["precision"] == 1


def test_each_seeded_case_can_be_fully_found_by_its_truth_text():
    # A finding that restates the key's truth, in a listed category, must match its defect.
    for key in KEYS.values():
        findings = [f(d["categories"][0], d["truth"], d["location"]) for d in key["defects"]]
        s = score(findings, key)
        assert s["missed"] == [] and s["false_positives"] == [], key["id"]


def test_clean_case_counts_every_finding_as_false_positive():
    s = score([f("power", "sample size looks small")], KEYS["t2d-ni-clean-304"])
    assert s["recall"] is None and len(s["false_positives"]) == 1


def test_wrong_category_and_noise_are_not_credited():
    s = score([f("other", "familywise error inflated"), f("power", "the SAP is long")], KEYS["t2d-ni-301"])
    assert s["recall"] == 0 and len(s["false_positives"]) == 2


def test_session_id_is_parsed_from_agent_output():
    assert parse_session("session ab12cd34ef56\n\nmemo text") == "ab12cd34ef56"
