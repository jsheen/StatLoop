"""Append-only JSONL audit trail. Stores hashes and versions, never document text.

Each record carries the hash of the previous one (`prev`), so editing or deleting any
earlier line breaks the chain, which `verify` detects."""

import hashlib
import json
import threading
from datetime import datetime, timezone
from pathlib import Path


def sha256(obj) -> str:
    data = obj if isinstance(obj, bytes) else json.dumps(obj, sort_keys=True, default=str).encode()
    return hashlib.sha256(data).hexdigest()


class AuditLog:
    def __init__(self, path: Path, image: str):
        self.path = path
        self.image = image
        self._lock = threading.Lock()
        path.parent.mkdir(parents=True, exist_ok=True)
        lines = path.read_text().splitlines() if path.exists() else []
        self._prev = sha256(lines[-1].encode()) if lines else "0" * 64

    def append(self, record: dict) -> dict:
        with self._lock:
            full = {"ts": datetime.now(timezone.utc).isoformat(), "image": self.image, **record, "prev": self._prev}
            line = json.dumps(full, sort_keys=True, default=str)
            with self.path.open("a") as f:
                f.write(line + "\n")
            self._prev = sha256(line.encode())
        return full


def verify(path: Path) -> int | None:
    """Return the 1-based line number where the hash chain first breaks, or None if intact."""
    prev = "0" * 64
    for i, line in enumerate(path.read_text().splitlines(), 1):
        if json.loads(line).get("prev") != prev:
            return i
        prev = sha256(line.encode())
    return None
