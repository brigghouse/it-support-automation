"""Collect recent system logs, redact them, and zip them for a support ticket.

Usage (the user runs this when the service desk asks for logs):

    python3 -m supportdiag.collect_logs --ticket INC-20417
    python3 -m supportdiag.collect_logs --path ~/.config/app/app.log --max-lines 2000

Only the last ``--max-lines`` lines of each source are kept. Emails, IP and
MAC addresses are pseudonymised; tokens, passwords and API keys are removed.
"""

from __future__ import annotations

import argparse
import socket
import sys
from collections import deque
from pathlib import Path
from typing import Iterable, Optional, Sequence

from .common import Bundle, Runner, detect_platform, run_command, safe_name, utc_stamp
from .redact import Redactor

DEFAULT_FILES = {
    "Linux": ["/var/log/syslog", "/var/log/messages", "/var/log/dpkg.log", "/var/log/apt/history.log"],
    "macOS": ["/var/log/system.log", "/var/log/install.log"],
}

DEFAULT_COMMANDS = {
    "Linux": [
        ("journal-warnings.txt", ["journalctl", "--no-pager", "-p", "warning", "-n", "2000", "--since", "-24h"]),
        ("journal-boot-errors.txt", ["journalctl", "--no-pager", "-b", "-p", "err"]),
    ],
    "macOS": [
        ("unified-log-errors.txt", ["log", "show", "--last", "1h", "--style", "compact", "--predicate", "messageType == error"]),
    ],
}


def tail_file(path: Path, max_lines: int) -> str:
    with path.open("r", encoding="utf-8", errors="replace") as handle:
        return "".join(deque(handle, maxlen=max_lines))


def tail_text(text: str, max_lines: int) -> str:
    lines = text.splitlines(keepends=True)
    return "".join(lines[-max_lines:])


def collect(
    output_dir: Path,
    ticket: str = "",
    extra_paths: Iterable[str] = (),
    max_lines: int = 5000,
    keep_private_ips: bool = False,
    include_defaults: bool = True,
    runner: Runner = run_command,
    platform_name: Optional[str] = None,
    hostname: Optional[str] = None,
) -> Path:
    platform_name = platform_name or detect_platform()
    hostname = hostname or socket.gethostname()
    redactor = Redactor(keep_private_ips=keep_private_ips)
    bundle = Bundle(redactor)
    skipped: list[dict] = []

    paths = list(DEFAULT_FILES.get(platform_name, [])) if include_defaults else []
    paths.extend(str(Path(p).expanduser()) for p in extra_paths)

    for raw in paths:
        path = Path(raw)
        if not path.is_file():
            skipped.append({"source": raw, "reason": "not found"})
            continue
        try:
            text = tail_file(path, max_lines)
        except PermissionError:
            skipped.append({"source": raw, "reason": "permission denied (run with sudo if second line asked for it)"})
            continue
        bundle.add_text(f"files/{safe_name(path.name)}", text, source=raw)

    if include_defaults:
        for name, command in DEFAULT_COMMANDS.get(platform_name, []):
            result = runner(command, 60)
            if not result.available:
                skipped.append({"source": result.command, "reason": "command not available"})
                continue
            bundle.add_text(f"commands/{name}", tail_text(result.as_text(), max_lines), source=result.command)

    archive = output_dir / f"logs-{safe_name(ticket or 'no-ticket')}-{utc_stamp()}.zip"
    metadata = {
        "tool": "supportdiag.collect_logs",
        "ticket": ticket,
        "platform": platform_name,
        "host": hostname,
        "maxLinesPerSource": max_lines,
        "skipped": skipped,
    }
    return bundle.write_zip(archive, metadata)


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Collect and redact recent logs for a support ticket.")
    parser.add_argument("--ticket", default="", help="Ticket reference, e.g. INC-20417")
    parser.add_argument("--path", action="append", default=[], help="Extra log file to include (repeatable)")
    parser.add_argument("--max-lines", type=int, default=5000, help="Keep the last N lines of each source")
    parser.add_argument("--output-dir", default=str(Path.home() / "Desktop"), help="Where to save the zip")
    parser.add_argument("--keep-private-ips", action="store_true", help="Do not mask 10.x/172.16-31.x/192.168.x addresses")
    parser.add_argument("--only-paths", action="store_true", help="Skip the default system logs")
    args = parser.parse_args(argv)

    out = Path(args.output_dir).expanduser()
    if not out.is_dir():
        out = Path.cwd()
    archive = collect(
        out, ticket=args.ticket, extra_paths=args.path, max_lines=args.max_lines,
        keep_private_ips=args.keep_private_ips, include_defaults=not args.only_paths,
    )
    print(f"Saved {archive}")
    print("Email, IP and MAC addresses have been masked and passwords/tokens removed.")
    print("Please attach this file to your ticket. Do not post it in a public channel.")
    return 0


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main())
