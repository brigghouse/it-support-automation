import json
import zipfile
from pathlib import Path

import pytest

from supportdiag import collect_diagnostics, collect_logs
from supportdiag.common import CommandResult, run_command

FIXTURES = Path(__file__).parent / "fixtures"


def fake_runner(outputs):
    """Returns canned output per command name; anything else is 'not available'."""
    calls = []

    def runner(args, timeout):
        calls.append(list(args))
        key = args[0]
        if key in outputs:
            return CommandResult(" ".join(args), 0, outputs[key])
        return CommandResult(" ".join(args), None, "", available=False)

    runner.calls = calls
    return runner


def read_zip(path):
    with zipfile.ZipFile(path) as zf:
        return {name: zf.read(name).decode("utf-8") for name in zf.namelist()}


# ---------------------------------------------------------------- log collector

def test_log_collector_redacts_and_tails(tmp_path):
    log = tmp_path / "app.log"
    lines = [f"line {i} user{i}@contoso.co.uk from 10.0.0.{i % 250}\n" for i in range(100)]
    lines.append("refresh_token=abc123SECRET\n")
    log.write_text("".join(lines))

    archive = collect_logs.collect(tmp_path / "out", ticket="INC-20417", extra_paths=[str(log)],
                                   max_lines=10, include_defaults=False, hostname="test-host")
    files = read_zip(archive)
    content = files["files/app.log"]

    assert content.count("\n") == 10
    assert "line 99" in content and "line 89" not in content
    assert "@contoso.co.uk" not in content
    assert "abc123SECRET" not in content
    manifest = json.loads(files["manifest.json"])
    assert manifest["ticket"] == "INC-20417"
    assert manifest["redactions"]["EMAIL"] == 9
    assert manifest["files"][0]["lines"] == 10
    assert archive.name.startswith("logs-INC-20417-")


def test_log_collector_records_missing_sources_and_commands(tmp_path, monkeypatch):
    monkeypatch.setattr(collect_logs, "DEFAULT_FILES", {})
    runner = fake_runner({"journalctl": "Nov 20 08:12 host sshd[1]: Failed password for bob from 203.0.113.9\n"})
    archive = collect_logs.collect(tmp_path, extra_paths=[str(tmp_path / "missing.log")],
                                   runner=runner, platform_name="Linux", hostname="h")
    files = read_zip(archive)
    manifest = json.loads(files["manifest.json"])
    skipped = {s["source"]: s["reason"] for s in manifest["skipped"]}
    assert skipped[str(tmp_path / "missing.log")] == "not found"
    assert "203.0.113.9" not in files["commands/journal-warnings.txt"]
    assert "<IPV4-PUBLIC-1>" in files["commands/journal-warnings.txt"]


def test_log_collector_cli(tmp_path, capsys):
    log = tmp_path / "x.log"
    log.write_text("hello a@b.com\n")
    assert collect_logs.main(["--path", str(log), "--only-paths", "--output-dir", str(tmp_path), "--ticket", "SR-1"]) == 0
    out = capsys.readouterr().out
    assert "Saved" in out and "masked" in out
    assert list(tmp_path.glob("logs-SR-1-*.zip"))


# -------------------------------------------------------- diagnostics collector

LINUX_OUTPUTS = {
    "ip": (FIXTURES / "ip-brief-address.txt").read_text(),
    "apt": (FIXTURES / "apt-upgradable.txt").read_text(),
    "lsblk": (FIXTURES / "lsblk-luks.txt").read_text(),
    "ps": "  PID COMMAND  %CPU %MEM\n 1820 gnome-shell 12.0 3.1\n",
    "cat": "nameserver 192.168.0.1\nsearch contoso.local\n",
}


def ok_resolver(name):
    return ["20.190.159.2"]


def ok_connector(host, port, timeout):
    return 21.5


def test_diagnostics_bundle_on_linux(tmp_path):
    archive = collect_diagnostics.collect(
        tmp_path, ticket="INC-20417", runner=fake_runner(LINUX_OUTPUTS), resolver=ok_resolver,
        connector=ok_connector, platform_name="Linux", hostname="dev-ubuntu-07", disk_paths=[str(tmp_path)],
    )
    files = read_zip(archive)
    checks = {c["check"]: c for c in json.loads(files["checks.json"])}

    assert checks["Pending updates"]["value"] == "3 pending (1 security)"
    assert checks["Pending updates"]["status"] == "Warn"
    assert checks["Disk encryption (LUKS)"]["status"] == "Pass"
    assert checks["TCP login.microsoftonline.com:443"]["status"] == "Pass"
    assert "SUMMARY.txt" in files
    assert "192.168.1.23" not in files["network/addresses.txt"]
    assert "<IPV4-PRIVATE-1>" in files["network/addresses.txt"]
    manifest = json.loads(files["manifest.json"])
    assert manifest["host"] == "dev-ubuntu-07"
    assert manifest["overall"] in ("Warn", "Fail")


def test_missing_commands_do_not_break_the_bundle(tmp_path):
    archive = collect_diagnostics.collect(
        tmp_path, runner=fake_runner({}), network_tests=False, platform_name="Linux", hostname="h",
        disk_paths=[str(tmp_path)],
    )
    files = read_zip(archive)
    assert "(not available on this system)" in files["network/routes.txt"]
    checks = {c["check"]: c for c in json.loads(files["checks.json"])}
    assert checks["Disk encryption"]["status"] == "Unknown"


def test_dns_and_tcp_failures_are_reported(tmp_path):
    def bad_resolver(name):
        raise OSError("[Errno -2] Name or service not known")

    archive = collect_diagnostics.collect(
        tmp_path, runner=fake_runner({}), resolver=bad_resolver, connector=ok_connector,
        targets=("intranet.contoso.local",), platform_name="Linux", hostname="h", disk_paths=[str(tmp_path)],
    )
    files = read_zip(archive)
    assert "Fail     DNS intranet.contoso.local" in files["SUMMARY.txt"]
    assert json.loads(files["manifest.json"])["overall"] == "Fail"


def test_tcp_failure_after_dns_success():
    def refused(host, port, timeout):
        raise ConnectionRefusedError("Connection refused")

    checks = collect_diagnostics.network_checks(["a.example"], ok_resolver, refused)
    assert [c["status"] for c in checks] == ["Pass", "Fail"]
    assert checks[1]["value"] == "Connection refused"


def test_macos_filevault_check():
    on = CommandResult("fdesetup status", 0, "FileVault is On.\n")
    off = CommandResult("fdesetup status", 0, "FileVault is Off.\n")
    assert collect_diagnostics.encryption_check("macOS", on)["status"] == "Pass"
    assert collect_diagnostics.encryption_check("macOS", off)["status"] == "Fail"


def test_proxy_settings_merge_case_and_summarise_no_proxy():
    env = {"https_proxy": "http://proxy.contoso.local:8080", "NO_PROXY": "localhost,.contoso.local, 10.0.0.0/8"}
    assert collect_diagnostics.proxy_settings(env) == {"HTTPS_PROXY": "http://proxy.contoso.local:8080", "NO_PROXY": "3 entries"}


def test_proxy_credentials_never_reach_the_bundle(tmp_path, monkeypatch):
    monkeypatch.setenv("HTTPS_PROXY", "http://jsmith:Winter2026@proxy.contoso.local:8080")
    archive = collect_diagnostics.collect(tmp_path, runner=fake_runner({}), network_tests=False,
                                          platform_name="Linux", hostname="h", disk_paths=[str(tmp_path)])
    joined = "".join(read_zip(archive).values())
    assert "Winter2026" not in joined
    assert "proxy.contoso.local:8080" in joined


def test_disk_check_thresholds(monkeypatch):
    class Usage:
        total = 100 * 1024**3
        free = 8 * 1024**3

    monkeypatch.setattr(collect_diagnostics.shutil, "disk_usage", lambda p: Usage())
    result = collect_diagnostics.disk_checks(["/", "/home"])
    assert len(result) == 1, "same filesystem is reported once"
    assert result[0]["status"] == "Fail"


def test_cli_offline(tmp_path, capsys):
    assert collect_diagnostics.main(["--no-network-tests", "--output-dir", str(tmp_path), "--ticket", "INC-9"]) == 0
    assert "Saved" in capsys.readouterr().out
    assert list(tmp_path.glob("diag-bundle-INC-9-*.zip"))


# ------------------------------------------------------------------- run_command

def test_run_command_handles_missing_binary():
    r = run_command(["definitely-not-a-real-binary-xyz"])
    assert r.available is False
    assert "not available" in r.as_text()


def test_run_command_captures_output():
    r = run_command(["python3", "-c", "print('hi')"])
    assert r.ok and r.stdout.strip() == "hi"


@pytest.mark.parametrize("seconds", [5])
def test_run_command_times_out(seconds):
    r = run_command(["python3", "-c", f"import time; time.sleep({seconds})"], timeout=1)
    assert r.returncode is None and "timed out" in r.stderr
