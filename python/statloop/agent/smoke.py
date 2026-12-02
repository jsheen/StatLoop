"""End-to-end check of gate + stats with no LLM: runs the calls an agent would make.

    python -m statloop.agent.smoke
"""

import os
import sys
import uuid

import httpx

gate = httpx.Client(base_url=os.environ.get("STATLOOP_GATE_URL", "http://gate:8080"), timeout=600)
session = "smoke-" + uuid.uuid4().hex[:8]


def call(tool, args=None):
    return gate.post("/call", json={"session_id": session, "tool": tool, "args": args or {}}).json()


def main() -> int:
    checks = []
    n = call("two_prop_sample_size", {"p0": 0.30, "p1": 0.45})
    checks.append(("sample size n = 163 (162.33)", n.get("ok") and n["result"]["n_per_arm"] == 163))
    a = call("exact_type1_error", {"n": 163, "p": 0.30})
    checks.append(("exact alpha at p = .30 is 0.0249",
                   a.get("ok") and round(a["result"]["alpha_at_p"], 4) == 0.0249))
    checks.append(("sup alpha exceeds 0.025", a.get("ok") and a["result"]["controls_alpha"] is False))
    checks.append(("unknown tool blocked", call("run_python", {"code": "1"})["allowed"] is False))
    checks.append(("path escape blocked",
                   call("read_document", {"path": "../etc/passwd"}).get("rule") == "documents_confined"))
    f = call("submit_finding", {"severity": "major", "category": "power", "claim": "smoke",
                                "citation": "smoke", "check_run_ids": [n["run_id"], a["run_id"]]})
    checks.append(("supported finding accepted", f.get("ok") is True))

    # Type 2 diabetes use case.
    s2 = call("ni_sample_size", {"margin": 0.3, "sd": 1.1, "alpha": 0.0125, "power": 0.9,
                                 "dropout": 0.28, "stated_n_per_arm": 468})
    checks.append(("SURPASS-2 sizing reproduced (464 vs 468 stated)",
                   s2.get("ok") and s2["result"]["randomized_per_arm"]["control"] == 464))
    sap = call("ni_sample_size", {"margin": 0.3, "sd": 1.1, "power": 0.9, "dropout": 0.2,
                                  "stated_n_per_arm": 300})
    checks.append(("SAP n = 300 per arm flagged (354 needed)",
                   sap.get("ok") and sap["result"]["stated_is_sufficient"] is False))
    nma_args = {"dataset": "evidence/incretin_hba1c.json", "reference": "placebo",
                "target": ["tirzepatide_15mg", "semaglutide_1mg"]}
    mixed = call("nma", {**nma_args, "estimands": ["efficacy", "treatment_regimen"]})
    checks.append(("mixed-estimand NMA blocked", mixed.get("rule") == "estimand_consistent"))
    m = call("nma", {**nma_args, "estimands": ["efficacy"]})
    checks.append(("NMA on the 8 efficacy-estimand trials: tirzepatide 15 mg better than semaglutide 1 mg",
                   m.get("ok") and len(m["result"]["provenance"]["studies"]) == 8
                   and -0.8 < m["result"]["posterior"]["mean"] < -0.1))
    checks.append(("prior from an unknown run blocked",
                   call("design_assurance", {"n_per_arm": 354, "prior_run_id": "nope"}).get("rule") == "prior_provenance"))
    da = call("design_assurance", {"n_per_arm": 354, "prior_run_id": m.get("run_id", ""), "n_sim": 500})
    checks.append(("assurance runs on the NMA prior, null scenarios controlled",
                   da.get("ok") and all(x["controls_alpha"] for x in da["result"]["null_scenarios"])))
    g = call("graph_check", {"hypotheses": ["NI", "SUP", "W", "TIR"], "weights": [1, 0, 0, 0],
                             "transitions": [[0, 1, 0, 0], [0, 0, 1, 1], [0, 0, 0, 0], [0, 0, 0, 0]],
                             "n_sim": 4000})
    checks.append(("SAP multiplicity graph invalid (FWER ~0.049)",
                   g.get("ok") and g["result"]["valid_structure"] is False and g["result"]["max_fwer"] > 0.04))
    tir = call("design_assurance", {"n_per_arm": 300, "true_effect": -0.4, "hierarchy": ["tir_sup"],
                                    "cgm_fraction": 0.3, "p_disc": [0, 0], "p_rescue": [0, 0], "n_sim": 500})
    checks.append(("TIR power in a 30% CGM substudy well below 90%",
                   tir.get("ok") and tir["result"]["results"]["efficacy"]["tir_sup"]["p"] < 0.75))
    lg = call("design_longitudinal", {"n_per_arm": 200, "true_effect": -0.4, "n_sim": 60, "n_imputations": 5})
    checks.append(("longitudinal MMRM / MI / J2R runs with three null scenarios",
                   lg.get("ok") and len(lg["result"]["null_scenarios"]) == 3
                   and lg["result"]["results"]["efficacy"]["hba1c_ni"]["p"] > 0.8))
    ss = call("site_selection", {"n_sites": 20, "weights": [0, 0.25, 1], "n_sim": 200})
    tab = {r["design"]: r for r in ss["result"]["summary"]} if ss.get("ok") else {}
    opt, exp = tab.get("optimised (weight on representativeness 0.25)"), tab.get("baseline: most experienced sites")
    checks.append(("site selection on public data: optimised design dominates the most-experienced baseline",
                   bool(opt and exp) and opt["rate"] > exp["rate"] and opt["effective_n"] >= exp["effective_n"]
                   and len(ss["result"]["provenance"]["sites_sha256"]) == 64))

    for name, ok in checks:
        print(f"{'PASS' if ok else 'FAIL'}  {name}")
    if a.get("ok"):
        r = a["result"]
        print(f"\nexact alpha at p=.30: {r['alpha_at_p']:.5f}; max {r['sup_alpha']:.5f} at p={r['sup_at_p']}")
    if da.get("ok"):
        r = da["result"]["results"]
        print("assurance at 354 per arm (prior from NMA):",
              {e: {h: round(v["p"], 3) for h, v in r[e].items()} for e in r})
    return 0 if all(ok for _, ok in checks) else 1


if __name__ == "__main__":
    sys.exit(main())
