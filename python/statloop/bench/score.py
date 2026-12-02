"""Score a review session against a seeded-defect answer key.

    python -m statloop.bench.score audit/audit.jsonl benchmark/cases/t2d-ni-301/key.json [session_id]

Reads the accepted submit_finding calls from the audit log (the latest session with findings
unless one is given) and matches each to at most one defect: same category and at least one
of the defect's keywords in the claim or citation. Unmatched findings count as false positives.
"""

import json
import sys
from pathlib import Path


def load_findings(audit: Path, session: str | None) -> tuple[str, list[dict]]:
    recs = [json.loads(line) for line in audit.read_text().splitlines() if line.strip()]
    found = [r for r in recs if r.get("tool") == "submit_finding" and r.get("status") == "ok"]
    if session is None:
        if not found:
            raise SystemExit("no accepted findings in the audit log; pass the session id")
        session = found[-1]["session_id"]
    return session, [r["args"] for r in found if r["session_id"] == session]


def match(findings: list[dict], defects: list[dict]) -> tuple[dict[str, dict], list[dict]]:
    hits: dict[str, dict] = {}
    false_pos = []
    for f in findings:
        text = f"{f.get('claim', '')} {f.get('citation', '')}".lower()
        for d in defects:
            if d["id"] in hits or f.get("category") not in d["categories"]:
                continue
            if any(k.lower() in text for k in d["keywords"]):
                hits[d["id"]] = f
                break
        else:
            false_pos.append(f)
    return hits, false_pos


def score(findings: list[dict], key: dict) -> dict:
    defects = key["defects"]
    hits, fp = match(findings, defects)
    tp = len(hits)
    return {
        "case": key.get("id"), "n_defects": len(defects), "n_findings": len(findings),
        "found": sorted(hits), "missed": [d["id"] for d in defects if d["id"] not in hits],
        "false_positives": [f["claim"] for f in fp],
        "recall": tp / len(defects) if defects else None,
        "precision": tp / len(findings) if findings else None,
    }


def fmt(x: float | None) -> str:
    return "n/a" if x is None else f"{x:.2f}"


def main(argv: list[str]) -> int:
    audit, key = Path(argv[0]), json.loads(Path(argv[1]).read_text())
    session, findings = load_findings(audit, argv[2] if len(argv) > 2 else None)
    s = score(findings, key)
    print(f"session {session}: {len(findings)} findings")
    print(f"recall {fmt(s['recall'])}  precision {fmt(s['precision'])}  "
          f"false positives {len(s['false_positives'])}")
    for d in s["found"]:
        print(f"  FOUND   {d}")
    for d in s["missed"]:
        print(f"  MISSED  {d}")
    for c in s["false_positives"]:
        print(f"  EXTRA   {c[:100]}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
