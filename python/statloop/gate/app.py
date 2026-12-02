"""Policy gate: the agent's only route to tools and documents.

Every call is checked against policy.decide, logged, and then either run or refused with
a reason the agent can use to replan.
"""

import json
import os
import uuid
from pathlib import Path

import httpx
from fastapi import FastAPI
from pydantic import BaseModel, Field

from .audit import AuditLog, sha256
from .policy import Session, decide
from .registry import REGISTRY, DesignAssuranceArgs, DesignLongitudinalArgs, NmaArgs, ReadDocumentArgs, SiteSelectionArgs, SubmitFindingArgs

TEXT_SUFFIXES = {".txt", ".md", ".json"}
CONTRAST_FIELDS = ("study", "treatment", "comparator", "estimate", "se", "ci_low", "ci_high", "ci_level")


def stats_payload(args, session: Session, docs_root: Path) -> tuple[dict, dict]:
    """Build the request the stats service receives, plus provenance to return with the result.

    The gate, not the agent, loads evidence files and earlier results, so the numbers a
    tool runs on always trace to a document or a logged run."""
    if isinstance(args, NmaArgs):
        raw = (docs_root / args.dataset).read_bytes()
        # One estimand per study: when a study reports several, keep the first one listed.
        rows, seen = [], set()
        for est in args.estimands:
            for r in json.loads(raw)["contrasts"]:
                k = (r["study"], r["treatment"], r["comparator"])
                if r.get("estimand") == est and k not in seen:
                    rows.append(r); seen.add(k)
        if not rows:
            raise ValueError(f"no contrasts in {args.dataset} for estimands {args.estimands}")
        contrasts = [{k: r[k] for k in CONTRAST_FIELDS if k in r} for r in rows]
        payload = {"contrasts": contrasts, "reference": args.reference, "target": args.target,
                   "tau_prior_sd": args.tau_prior_sd}
        prov = {"dataset": args.dataset, "dataset_sha256": sha256(raw), "estimands": args.estimands,
                "studies": sorted({r["study"] for r in rows}), "n_contrasts": len(rows),
                "mixing_rationale": args.mixing_rationale}
        return payload, prov
    if isinstance(args, (DesignAssuranceArgs, DesignLongitudinalArgs)):
        payload = args.model_dump(exclude_none=True, exclude={"prior_run_id"})
        prov = {}
        if args.prior_run_id:
            pred = session.results[args.prior_run_id]["predictive_new_trial"]
            payload |= {"prior_mean": pred["mean"], "prior_sd": pred["sd"]}
            prov = {"prior_from_run": args.prior_run_id, "prior_mean": pred["mean"], "prior_sd": pred["sd"]}
        return payload, prov
    if isinstance(args, SiteSelectionArgs):
        craw = (docs_root / args.counties_dataset).read_bytes(); sraw = (docs_root / args.sites_dataset).read_bytes()
        cj, sj = json.loads(craw), json.loads(sraw)
        ckeys = ("lat", "lon", "adults", "diabetes_prev", "state")
        skeys = ("site_id", "facility", "city", "state", "lat", "lon", "n_trials", "n_recruiting")
        payload = args.model_dump(exclude={"counties_dataset", "sites_dataset"}) | {
            "counties": [{k: r[k] for k in ckeys if k in r} for r in cj["counties"]],
            "sites": [{k: r.get(k) for k in skeys} for r in sj["sites"]]}
        prov = {"counties_dataset": args.counties_dataset, "counties_sha256": sha256(craw),
                "sites_dataset": args.sites_dataset, "sites_sha256": sha256(sraw),
                "data_provenance": {"counties": cj.get("provenance"), "sites": sj.get("provenance")}}
        return payload, prov
    return args.model_dump(exclude_none=True), {}


class Call(BaseModel):
    session_id: str = Field(min_length=1)
    tool: str
    args: dict = Field(default_factory=dict)
    model: str | None = None
    prompt_sha256: str | None = None


def create_app(
    docs_root: Path | None = None,
    audit_path: Path | None = None,
    stats_client: httpx.Client | None = None,
) -> FastAPI:
    docs_root = docs_root or Path(os.environ.get("STATLOOP_DOCS", "/docs"))
    audit = AuditLog(
        audit_path or Path(os.environ.get("STATLOOP_AUDIT", "/audit/audit.jsonl")),
        image=os.environ.get("STATLOOP_IMAGE", "dev"),
    )
    stats = stats_client or httpx.Client(
        base_url=os.environ.get("STATLOOP_STATS_URL", "http://stats:8000"), timeout=600
    )
    sessions: dict[str, Session] = {}
    app = FastAPI(title="StatLoop gate")

    def run_builtin(args) -> dict:
        if isinstance(args, ReadDocumentArgs):
            path = (docs_root / args.path).resolve()
            if path.suffix.lower() not in TEXT_SUFFIXES:
                raise ValueError(f"only {sorted(TEXT_SUFFIXES)} documents can be read for now")
            return {"path": args.path, "text": path.read_text()}
        if isinstance(args, SubmitFindingArgs):
            return {"recorded": True, "finding": args.model_dump()}
        # list_documents
        root = docs_root.resolve()
        return {"documents": sorted(str(p.relative_to(root)) for p in root.rglob("*") if p.is_file())}

    @app.get("/health")
    def health():
        return {"status": "ok", "image": audit.image}

    @app.get("/tools")
    def tools():
        return {n: {"description": s.description, "schema": s.args.model_json_schema()}
                for n, s in REGISTRY.items()}

    @app.post("/call")
    def call(c: Call):
        session = sessions.setdefault(c.session_id, Session())
        run_id = uuid.uuid4().hex[:12]
        base = {
            "run_id": run_id, "session_id": c.session_id, "tool": c.tool,
            "args_sha256": sha256(c.args), "model": c.model, "prompt_sha256": c.prompt_sha256,
        }
        d = decide(c.tool, c.args, session, docs_root)
        if not d.allowed:
            audit.append({**base, "decision": "blocked", "rule": d.rule, "reason": d.reason})
            return {"run_id": run_id, "allowed": False, "rule": d.rule, "reason": d.reason}

        try:
            if REGISTRY[c.tool].kind == "stats":
                payload, prov = stats_payload(d.args, session, docs_root)
                r = stats.post(f"/{c.tool}", json=payload)
                result = r.json()
                if r.status_code != 200:
                    raise ValueError(result.get("error", f"stats returned {r.status_code}"))
                if prov:
                    result["provenance"] = prov
            else:
                result = run_builtin(d.args)
        except Exception as e:  # tool failure: logged, reported, not counted as a check
            audit.append({**base, "decision": "allowed", "status": "error", "error": str(e)})
            return {"run_id": run_id, "allowed": True, "ok": False, "error": str(e)}

        session.runs[run_id] = c.tool
        session.results[run_id] = result
        audit.append({**base, "decision": "allowed", "status": "ok",
                      "args": c.args if c.tool != "read_document" else {"path": c.args.get("path")},
                      "provenance": result.get("provenance"),
                      "result_sha256": sha256(result)})
        return {"run_id": run_id, "allowed": True, "ok": True, "result": result}

    return app


app = create_app() if os.environ.get("STATLOOP_GATE_AUTOSTART", "1") == "1" else None
