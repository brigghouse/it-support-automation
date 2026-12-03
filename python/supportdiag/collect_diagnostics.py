"""One-click diagnostics bundle for Linux and macOS users.

The service desk asks the user to run:

    python3 -m supportdiag.collect_diagnostics --ticket INC-20417

It gathers OS, uptime, disk, memory, network, DNS, connectivity, proxy,
top processes, pending updates and disk-encryption status; writes a short
human-readable summary; redacts everything; and saves one zip to attach to
the ticket. It needs no admin rights and changes nothing on the machine.
"""

from __future__ import annotations

import argparse
import json
import os
import platform
import shutil
import socket
import sys
import time
from pathlib import Path
from typing import Callable, Optional, Sequence

from .common import Bundle, CommandResult, Runner, detect_platform, run_command, safe_name, utc_stamp
from .redact import Redactor

DEFAULT_TARGETS = ("login.microsoftonline.com", "outlook.office365.com")

COMMANDS = {
    "Linux": [
        ("network/addresses.txt", ["ip", "-brief", "address"]),
        ("network/routes.txt", ["ip", "route"]),
        ("network/resolv.conf.txt", ["cat", "/etc/resolv.conf"]),
        ("network/resolvectl.txt", ["resolvectl", "status"]),
        ("system/processes.txt", ["ps", "-eo", "pid,comm,%cpu,%mem", "--sort=-%cpu"]),
        ("system/memory.txt", ["free", "-m"]),
        ("system/updates.txt", ["apt", "list", "--upgradable"]),
        ("security/encryption.txt", ["lsblk", "-o", "NAME,TYPE,FSTYPE,MOUNTPOINT"]),
    ],
    "macOS": [
        ("network/addresses.txt", ["ifconfig"]),
        ("network/routes.txt", ["netstat", "-rn", "-f", "inet"]),
        ("network/dns.txt", ["scutil", "--dns"]),
        ("network/proxy.txt", ["scutil", "--proxy"]),
        ("system/processes.txt", ["ps", "-Ao", "pid,comm,%cpu,%mem", "-r"]),
        ("system/memory.txt", ["vm_stat"]),
        ("security/encryption.txt", ["fdesetup", "status"]),
        ("security/firewall.txt", ["/usr/libexec/ApplicationFirewall/socketfilterfw", "--getglobalstate"]),
    ],
}

Resolver = Callable[[str], list]
Connector = Callable[[str, int, float], float]


def resolve(name: str) -> list:
    infos = socket.getaddrinfo(name, None)
    return sorted({info[4][0] for info in infos})


def connect(host: str, port: int, timeout: float) -> float:
    start = time.monotonic()
    with socket.create_connection((host, port), timeout=timeout):
        pass
    return round((time.monotonic() - start) * 1000, 1)


def uptime_seconds() -> Optional[float]:
    try:
        return float(Path("/proc/uptime").read_text().split()[0])
    except (OSError, ValueError, IndexError):
        return None


def disk_checks(paths: Sequence[str]) -> list:
    results = []
    seen = set()
    for p in paths:
        try:
            usage = shutil.disk_usage(p)
        except OSError:
            continue
        key = (usage.total, usage.free)
        if key in seen:
            continue
        seen.add(key)
        free_pct = round(usage.free / usage.total * 100, 1) if usage.total else 0.0
        status = "Fail" if free_pct < 10 else "Warn" if free_pct < 20 else "Pass"
        results.append({
            "check": f"Free space {p}", "status": status,
            "value": f"{usage.free / 1024**3:.1f} GB free of {usage.total / 1024**3:.1f} GB ({free_pct}%)",
        })
    return results


def proxy_settings(environ: Optional[dict] = None) -> dict:
    """Proxy settings from the environment, upper- and lower-case names merged."""
    env = os.environ if environ is None else environ
    found = {}
    for name in ("HTTPS_PROXY", "HTTP_PROXY", "ALL_PROXY"):
        value = env.get(name) or env.get(name.lower())
        if value:
            found[name] = value
    no_proxy = env.get("NO_PROXY") or env.get("no_proxy")
    if no_proxy:
        found["NO_PROXY"] = f"{len([e for e in no_proxy.split(',') if e.strip()])} entries"
    return found


def network_checks(targets: Sequence[str], resolver: Resolver, connector: Connector, timeout: float = 3.0) -> list:
    results = []
    for name in targets:
        try:
            addresses = resolver(name)
            results.append({"check": f"DNS {name}", "status": "Pass", "value": ", ".join(addresses[:4])})
        except OSError as exc:
            results.append({"check": f"DNS {name}", "status": "Fail", "value": str(exc)})
            continue
        try:
            ms = connector(name, 443, timeout)
            results.append({"check": f"TCP {name}:443", "status": "Pass", "value": f"connected in {ms} ms"})
        except OSError as exc:
            results.append({"check": f"TCP {name}:443", "status": "Fail", "value": str(exc) or exc.__class__.__name__})
    return results


def update_check(platform_name: str, result: Optional[CommandResult]) -> Optional[dict]:
    if platform_name != "Linux" or result is None or not result.ok:
        return None
    pending = [line for line in result.stdout.splitlines() if "/" in line and "upgradable" in line]
    security = [line for line in pending if "-security" in line]
    status = "Warn" if security else "Pass"
    return {"check": "Pending updates", "status": status, "value": f"{len(pending)} pending ({len(security)} security)"}


def encryption_check(platform_name: str, result: Optional[CommandResult]) -> Optional[dict]:
    if result is None or not result.ok:
        return {"check": "Disk encryption", "status": "Unknown", "value": "could not be read"}
    text = result.stdout
    if platform_name == "macOS":
        on = "FileVault is On" in text
        return {"check": "Disk encryption (FileVault)", "status": "Pass" if on else "Fail", "value": text.strip().splitlines()[0] if text.strip() else ""}
    on = "crypt" in text
    return {"check": "Disk encryption (LUKS)", "status": "Pass" if on else "Warn", "value": "dm-crypt volume present" if on else "no dm-crypt volume found"}


def render_summary(meta: dict, checks: list) -> str:
    lines = [
        f"Diagnostics for ticket {meta.get('ticket') or '(none)'}",
        f"Host: {meta['host']}   OS: {meta['os']}   Collected: {meta['collectedUtc']}",
        "",
        f"{'STATUS':<8} CHECK / VALUE",
    ]
    order = {"Fail": 0, "Warn": 1, "Unknown": 2, "Pass": 3}
    for c in sorted(checks, key=lambda c: order.get(c["status"], 9)):
        lines.append(f"{c['status']:<8} {c['check']}: {c['value']}")
    return "\n".join(lines) + "\n"


def collect(
    output_dir: Path,
    ticket: str = "",
    targets: Sequence[str] = DEFAULT_TARGETS,
    network_tests: bool = True,
    keep_private_ips: bool = False,
    runner: Runner = run_command,
    resolver: Resolver = resolve,
    connector: Connector = connect,
    platform_name: Optional[str] = None,
    hostname: Optional[str] = None,
    disk_paths: Sequence[str] = ("/", str(Path.home())),
) -> Path:
    platform_name = platform_name or detect_platform()
    hostname = hostname or socket.gethostname()
    redactor = Redactor(keep_private_ips=keep_private_ips)
    bundle = Bundle(redactor)
    checks: list = []

    os_text = f"{platform.system()} {platform.release()} ({platform.machine()})"
    if platform_name == "macOS":
        os_text = f"macOS {platform.mac_ver()[0]} ({platform.machine()})"

    up = uptime_seconds()
    if up is not None:
        days = round(up / 86400, 1)
        checks.append({"check": "Uptime", "status": "Warn" if days > 14 else "Pass", "value": f"{days} days"})

    checks.extend(disk_checks(disk_paths))

    results: dict = {}
    for name, command in COMMANDS.get(platform_name, []):
        res = runner(command, 30)
        results[name] = res
        bundle.add_text(name, res.as_text(), source=res.command)

    upd = update_check(platform_name, results.get("system/updates.txt"))
    if upd:
        checks.append(upd)
    checks.append(encryption_check(platform_name, results.get("security/encryption.txt")))

    proxies = proxy_settings()
    checks.append({"check": "Proxy (environment)", "status": "Pass", "value": ", ".join(f"{k}={v}" for k, v in proxies.items()) or "none"})

    if network_tests:
        checks.extend(network_checks(targets, resolver, connector))

    meta = {
        "tool": "supportdiag.collect_diagnostics",
        "ticket": ticket,
        "platform": platform_name,
        "os": os_text,
        "host": hostname,
        "collectedUtc": utc_stamp(),
    }
    overall = "Fail" if any(c["status"] == "Fail" for c in checks) else "Warn" if any(c["status"] in ("Warn", "Unknown") for c in checks) else "Pass"
    meta["overall"] = overall

    bundle.add_text("SUMMARY.txt", render_summary(meta, checks))
    bundle.add_text("checks.json", json.dumps(checks, indent=2))

    archive = output_dir / f"diag-bundle-{safe_name(ticket or hostname)}-{meta['collectedUtc']}.zip"
    return bundle.write_zip(archive, meta)


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Collect a redacted diagnostics bundle for the service desk.")
    parser.add_argument("--ticket", default="", help="Ticket reference, e.g. INC-20417")
    parser.add_argument("--target", action="append", help="Host to test DNS and TCP 443 against (repeatable)")
    parser.add_argument("--no-network-tests", action="store_true", help="Skip DNS/TCP tests (offline machine)")
    parser.add_argument("--keep-private-ips", action="store_true", help="Do not mask private IP addresses")
    parser.add_argument("--output-dir", default=str(Path.home() / "Desktop"), help="Where to save the zip")
    args = parser.parse_args(argv)

    out = Path(args.output_dir).expanduser()
    if not out.is_dir():
        out = Path.cwd()
    print("Collecting diagnostics. This takes under a minute and changes nothing on your computer...")
    archive = collect(
        out, ticket=args.ticket, targets=tuple(args.target or DEFAULT_TARGETS),
        network_tests=not args.no_network_tests, keep_private_ips=args.keep_private_ips,
    )
    print(f"Done. Saved {archive}")
    print("Email, IP and MAC addresses are masked; no passwords or files from your documents are included.")
    print("Please attach the zip to your ticket or reply to the service desk email with it.")
    return 0


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main())
