"""Shared helpers: running commands safely and writing the output bundle."""

from __future__ import annotations

import datetime as _dt
import hashlib
import json
import platform
import re
import shutil
import subprocess
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Optional, Sequence

from .redact import Redactor


@dataclass
class CommandResult:
    command: str
    returncode: Optional[int]
    stdout: str
    stderr: str = ""
    available: bool = True

    @property
    def ok(self) -> bool:
        return self.available and self.returncode == 0

    def as_text(self) -> str:
        if not self.available:
            return f"$ {self.command}\n(not available on this system)\n"
        body = self.stdout.rstrip()
        if self.stderr.strip():
            body += f"\n[stderr]\n{self.stderr.rstrip()}"
        return f"$ {self.command}\n(exit {self.returncode})\n{body}\n"


Runner = Callable[[Sequence[str], int], CommandResult]


def run_command(args: Sequence[str], timeout: int = 20) -> CommandResult:
    """Run a command without a shell. Missing binaries and timeouts are results, not crashes."""
    display = " ".join(args)
    if shutil.which(args[0]) is None:
        return CommandResult(display, None, "", available=False)
    try:
        proc = subprocess.run(  # noqa: S603 - fixed argument lists, never a shell
            list(args), capture_output=True, text=True, timeout=timeout, check=False,
            errors="replace",
        )
        return CommandResult(display, proc.returncode, proc.stdout, proc.stderr)
    except subprocess.TimeoutExpired:
        return CommandResult(display, None, "", f"timed out after {timeout}s")


def detect_platform() -> str:
    system = platform.system()
    return {"Darwin": "macOS", "Linux": "Linux", "Windows": "Windows"}.get(system, system)


def safe_name(text: str) -> str:
    return re.sub(r"[^A-Za-z0-9._-]+", "-", text).strip("-") or "unknown"


def utc_stamp(now: Optional[_dt.datetime] = None) -> str:
    now = now or _dt.datetime.now(_dt.timezone.utc)
    return now.strftime("%Y%m%dT%H%M%SZ")


class Bundle:
    """Collects redacted text files and writes them to a zip with a manifest.

    Only redacted content is ever written. The manifest records a SHA-256 of
    each redacted file so second line can confirm nothing changed in transit.
    """

    def __init__(self, redactor: Redactor):
        self.redactor = redactor
        self.files: dict[str, str] = {}
        self.manifest_files: list[dict] = []

    def add_text(self, name: str, text: str, source: str = "") -> None:
        clean = self.redactor.redact(text)
        self.files[name] = clean
        self.manifest_files.append({
            "name": name,
            "source": self.redactor.redact(source) if source else "",
            "lines": clean.count("\n") + (0 if clean.endswith("\n") or not clean else 1),
            "sha256": hashlib.sha256(clean.encode("utf-8")).hexdigest(),
        })

    def write_zip(self, path: Path, metadata: dict) -> Path:
        manifest = dict(metadata)
        manifest["files"] = self.manifest_files
        manifest["redactions"] = self.redactor.summary()
        path.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
            for name, content in self.files.items():
                zf.writestr(name, content)
            zf.writestr("manifest.json", json.dumps(manifest, indent=2, sort_keys=True))
        return path
