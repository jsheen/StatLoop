"""Append-only JSONL audit trail. Stores hashes and versions, never document text."""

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

    def append(self, record: dict) -> dict:
        full = {"ts": datetime.now(timezone.utc).isoformat(), "image": self.image, **record}
        line = json.dumps(full, sort_keys=True, default=str)
        with self._lock, self.path.open("a") as f:
            f.write(line + "\n")
        return full
