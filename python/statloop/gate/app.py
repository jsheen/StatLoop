"""Policy gate: the agent's only route to tools and documents.

Every call is checked against policy.decide, logged, and then either run or refused with
a reason the agent can use to replan.
"""

import os
import uuid
from pathlib import Path

import httpx
from fastapi import FastAPI
from pydantic import BaseModel, Field

from .audit import AuditLog, sha256
from .policy import Session, decide
from .registry import REGISTRY, ReadDocumentArgs, SubmitFindingArgs

TEXT_SUFFIXES = {".txt", ".md", ".json"}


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
        base_url=os.environ.get("STATLOOP_STATS_URL", "http://stats:8000"), timeout=60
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
                r = stats.post(f"/{c.tool}", json=d.args.model_dump(exclude_none=True))
                result = r.json()
                if r.status_code != 200:
                    raise ValueError(result.get("error", f"stats returned {r.status_code}"))
            else:
                result = run_builtin(d.args)
        except Exception as e:  # tool failure: logged, reported, not counted as a check
            audit.append({**base, "decision": "allowed", "status": "error", "error": str(e)})
            return {"run_id": run_id, "allowed": True, "ok": False, "error": str(e)}

        session.runs[run_id] = c.tool
        audit.append({**base, "decision": "allowed", "status": "ok",
                      "args": c.args if c.tool != "read_document" else {"path": c.args.get("path")},
                      "result_sha256": sha256(result)})
        return {"run_id": run_id, "allowed": True, "ok": True, "result": result}

    return app


app = create_app() if os.environ.get("STATLOOP_GATE_AUTOSTART", "1") == "1" else None
