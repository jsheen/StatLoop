"""End-to-end check of gate + stats with no LLM: runs the calls an agent would make.

    python -m statloop.agent.smoke
"""

import os
import sys
import uuid

import httpx

gate = httpx.Client(base_url=os.environ.get("STATLOOP_GATE_URL", "http://gate:8080"), timeout=120)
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
    for name, ok in checks:
        print(f"{'PASS' if ok else 'FAIL'}  {name}")
    if a.get("ok"):
        r = a["result"]
        print(f"\nexact alpha at p=.30: {r['alpha_at_p']:.5f}; max {r['sup_alpha']:.5f} at p={r['sup_at_p']}")
    return 0 if all(ok for _, ok in checks) else 1


if __name__ == "__main__":
    sys.exit(main())
