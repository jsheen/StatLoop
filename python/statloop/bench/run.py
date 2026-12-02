"""Run the review agent on every benchmark case and score it. Run on the host (it drives
docker compose from the repository root). Each case's documents are mounted as the gate's only
documents, so the agent never sees other cases or the answer keys. Calls the Claude API.

    python -m statloop.bench.run                # all cases
    python -m statloop.bench.run t2d-pbo-302    # one case
"""

import json
import os
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

from .score import load_findings, score

ROOT = Path(__file__).resolve().parents[3]
CASES = ROOT / "benchmark" / "cases"
TASK = ("Review the protocol synopsis and statistical analysis plan in the documents folder. "
        "Record every statistical problem you find as a finding.")


def compose(args: list[str], docs: Path | None = None, capture: bool = False) -> subprocess.CompletedProcess:
    env = os.environ | ({"STATLOOP_DOCS_DIR": str(docs)} if docs else {})
    return subprocess.run(["docker", "compose", *args], env=env, check=True, text=True,
                          capture_output=capture, cwd=ROOT)


def parse_session(stdout: str) -> str:
    m = re.search(r"^session (\S+)", stdout, re.M)
    if not m:
        raise RuntimeError("agent output has no session id")
    return m.group(1)


def run_case(case: Path) -> dict:
    key = json.loads((case / "key.json").read_text())
    compose(["up", "-d", "--wait", "--force-recreate", "gate"], docs=case / "docs")
    out = compose(["run", "--rm", "agent", "statloop.agent.main", TASK], docs=case / "docs", capture=True)
    session = parse_session(out.stdout)
    _, findings = load_findings(ROOT / "audit" / "audit.jsonl", session)
    return {"session": session, **score(findings, key), "memo": out.stdout}


def main(argv: list[str]) -> int:
    cases = [CASES / c for c in argv] or sorted(p for p in CASES.iterdir() if (p / "key.json").is_file())
    results = []
    try:
        for case in cases:
            print(f"== {case.name}", flush=True)
            r = run_case(case)
            results.append(r)
            print(f"   found {len(r['found'])}/{r['n_defects']}, false positives {len(r['false_positives'])}")
    finally:
        compose(["up", "-d", "--wait", "--force-recreate", "gate"])  # back to the default documents
    tp = sum(len(r["found"]) for r in results)
    total = sum(r["n_defects"] for r in results)
    fp = sum(len(r["false_positives"]) for r in results)
    print(f"\noverall: {tp}/{total} defects found, {fp} false positives across {len(results)} cases")
    out = ROOT / "benchmark" / "results" / f"{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps({"task": TASK, "results": results}, indent=2))
    print(f"wrote {out.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
