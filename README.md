# it-support-automation

[![ci](https://github.com/brigghouse/it-support-automation/actions/workflows/ci.yml/badge.svg)](https://github.com/brigghouse/it-support-automation/actions/workflows/ci.yml)

The scripts and service desk documents a first- or second-line support
engineer builds in their first months on a Microsoft 365 desk:

- **`SupportOps`**: a PowerShell 7 module for joiners, movers and leavers in
  Microsoft 365 (Microsoft Graph and Exchange Online), on-prem Active
  Directory tasks, laptop health checks and network troubleshooting.
- **`supportdiag`**: Python scripts a Linux or macOS user can run to send the
  desk a diagnostics bundle or their logs, with emails, IPs and tokens
  removed first.
- **ITSM documents**: 10 worked tickets, 8 knowledge-base articles, an
  escalation matrix, handover and major incident templates, mapped to ITIL 4.
- **Intune policies as code**: Windows compliance and configuration policies
  in Microsoft Graph JSON, with a test that checks the security settings.

Everything is tested in CI. Nothing here was run against a production
tenant; see [Limits](#limits).

## Why I built it

I am a final-year BSc Cyber Security and Networks student in London, looking
for IT support, service desk, desktop support and junior systems administrator
roles. Job adverts for these roles ask for things usually shown by
certificates such as CompTIA A+, ITIL 4 Foundation, MD-102 or MS-900. I do not
hold those certificates. This repository is my attempt to show the same
skills as working, tested code and realistic service desk records that an
employer can read and question.

## What a report looks like

`Get-SODeviceHealth` checks disk, uptime, pending reboot, Windows Update,
BitLocker, Defender, top processes and network settings, and tells first line
what to do about each problem. This report was generated from a test fixture
(`tests/fixtures/device-raw-unhealthy.json`) and captured with Playwright:

![Device health report for a laptop with low disk space, BitLocker off and old updates](docs/images/device-health-report.png)

Regenerate it with `pwsh tools/New-ReportScreenshot.ps1` then
`node tools/screenshot.js`.

## Job requirement → where it is demonstrated

This table maps requirements that appear in IT support job adverts to files in
this repository. It is evidence of practice, **not a claim to hold any
certification**.

| Common job requirement | Where it is demonstrated | Related certificate syllabus (not held) |
| --- | --- | --- |
| Joiner/mover/leaver in Microsoft 365, licensing | `New-SOUser`, `Set-SOUserMove`, `Disable-SOUserLeaver`; [TKT-003](docs/itsm/tickets/TKT-003-request-new-starter.md), [TKT-004](docs/itsm/tickets/TKT-004-request-leaver.md) | MS-900, MD-102 |
| Exchange Online: shared mailboxes, auto-replies, permissions | Leaver steps 4 to 6 in `Disable-SOUserLeaver`, with a licence interlock | MS-900 |
| Active Directory: unlocks, resets, stale accounts | `Unlock-SOADAccount`, `Reset-SOADPassword`, `Get-SOStaleADObject`; [TKT-009](docs/itsm/tickets/TKT-009-standard-change-stale-accounts.md) | A+ (Core 2) |
| MFA, identity verification, social-engineering awareness | Mandatory `-IdentityVerifiedBy` on resets; [TKT-001](docs/itsm/tickets/TKT-001-incident-mfa-new-phone.md); [KB-001](docs/itsm/kb/KB-001-mfa-new-phone.md) | MS-900, A+ |
| Intune, compliance, BitLocker, Defender | [intune/](intune/), baseline test, [TKT-006](docs/itsm/tickets/TKT-006-major-incident-device-compliance.md), [TKT-008](docs/itsm/tickets/TKT-008-incident-bitlocker-recovery.md) | MD-102 |
| Windows troubleshooting | `Get-SODeviceHealth` and its HTML/JSON report; [KB-003](docs/itsm/kb/KB-003-outlook-profile-rebuild.md), [KB-006](docs/itsm/kb/KB-006-teams-audio.md), [KB-007](docs/itsm/kb/KB-007-onedrive-sync.md) | A+ (Core 2), MD-102 |
| Network troubleshooting (DNS, DHCP, proxy, VPN) | `Test-SOConnectivity` with a plain-English diagnosis; [TKT-002](docs/itsm/tickets/TKT-002-incident-vpn-hotel-wifi.md), [KB-002](docs/itsm/kb/KB-002-vpn-not-connecting.md) | A+ (Core 1) |
| Printers | [TKT-005](docs/itsm/tickets/TKT-005-incident-finance-printer.md), [KB-004](docs/itsm/kb/KB-004-printer-mapping.md) | A+ (Core 1) |
| Linux and macOS support | `python/supportdiag`, tested on Ubuntu and macOS in CI | A+ (Core 2) |
| Incident, request, problem and change management | [10 tickets](docs/itsm/README.md), [priority matrix](docs/itsm/priority-matrix.md), [ITIL 4 mapping](docs/itsm/itil4-mapping.md) | ITIL 4 Foundation |
| SLAs, prioritisation, escalation | [Priority matrix](docs/itsm/priority-matrix.md), [escalation matrix](docs/itsm/templates/escalation-matrix.md) | ITIL 4 Foundation |
| Clear, empathetic customer communication | Customer messages in every ticket; [major incident template](docs/itsm/templates/major-incident-comms-template.md) | - |
| Knowledge base writing | [8 KB articles](docs/itsm/kb/) | ITIL 4 Foundation |
| Spanish-speaking users / European desks | Every customer message in English and Spanish; 4 KB articles in Spanish | - |
| Security incidents (phishing) | [TKT-010](docs/itsm/tickets/TKT-010-incident-phishing-credentials.md), [KB-008](docs/itsm/kb/KB-008-report-phishing.md) | A+ (Core 2), MS-900 |
| PowerShell scripting and automation | `src/SupportOps`, 173 Pester tests, PSScriptAnalyzer clean | MD-102 |

## Run it safely

Requirements: PowerShell 7.2 or later. The device and network functions need
nothing else and change nothing.

```powershell
Import-Module ./src/SupportOps/SupportOps.psd1

# Read-only checks on the machine you are on (Windows, Linux or macOS)
Get-SODeviceHealth | Export-SODeviceHealthReport -Path ./health.html
Test-SOConnectivity | Select-Object -ExpandProperty Diagnosis
```

Functions that change accounts **always** support `-WhatIf` and `-Confirm`,
need a `-TicketId`, and write an audit line per change. Always run them with
`-WhatIf` first. `-WhatIf` still reads from the tenant (to check that groups
exist and that licences are free) but changes nothing and writes no audit
entries.

```powershell
# Needs the Microsoft.Graph and ExchangeOnlineManagement modules.
Connect-MgGraph -Scopes User.ReadWrite.All, GroupMember.ReadWrite.All, Group.Read.All,
    LicenseAssignment.ReadWrite.All, Organization.Read.All, User.RevokeSessions.All
Connect-ExchangeOnline   # for the leaver's mailbox steps

# 1. Dry run: shows the UPN, groups and licences for each new starter
Import-Csv ./examples/new-starters.csv |
    New-SOUser -Domain contoso.co.uk -TicketId SR-10422 -WhatIf

# 2. Leaver dry run: lists every step in order
Disable-SOUserLeaver -Identity tom.reed@contoso.co.uk -TicketId SR-10501 `
    -DelegateMailboxTo sarah.khan@contoso.co.uk -WhatIf
```

Group and licence rules per department live in
[`src/SupportOps/Config/department-map.json`](src/SupportOps/Config/department-map.json);
pass your own with `-DepartmentMapPath`. The audit trail is JSON lines,
by default in your local app-data folder (override with
`$env:SUPPORTOPS_AUDIT_PATH`).

Linux and macOS users run (Python 3.10+, standard library only):

```bash
cd python
python3 -m supportdiag.collect_diagnostics --ticket INC-20417
python3 -m supportdiag.collect_logs --ticket INC-20417 --path ~/app.log
```

### Design decisions a reviewer may want to check

- **Temporary passwords** come from a cryptographic RNG, skip look-alike
  characters (`0/O`, `1/l/I`) so they can be read out by phone, and are
  either stored with `Set-Secret` in a SecretManagement vault or returned as a
  `SecureString`. Tests check they never reach the audit log or any output
  stream. The audit writer refuses keys named like `password` or `token`.
- **Leaver order**: block sign-in, revoke sessions, convert the mailbox to
  shared and hide it from the address list, then remove licences, and only if the conversion worked, because
  removing the licence from a user mailbox starts deleting its data.
- **Mover** only removes groups that the department map manages; project
  groups and all-staff groups are never touched. `-KeepPreviousAccess`
  supports a handover period.
- **Failures do not hide each other**: each step is recorded as Done,
  WhatIf, Skipped or Failed, and the overall status is Completed, Partial,
  Failed or WhatIf.

## Tests and CI

| Check | Scope | Local result (3 Dec 2026, Ubuntu 24.04, PowerShell 7.4.6) |
| --- | --- | --- |
| Pester 5.7.1 | 173 tests; every Graph, Exchange, AD and SecretManagement call mocked | 173 passed, 87.3 % line coverage |
| PSScriptAnalyzer 1.25.0 | `src`, `tests`, `tools` | 0 findings; suppressions only with a written justification in code |
| pytest | `python/tests`, 37 tests | 37 passed, 95 % coverage |
| markdownlint, codespell, actionlint | Docs and workflow | Clean |

CI runs Pester on **windows-latest and ubuntu-latest**, pytest on Ubuntu and
macOS, and the linters; a final job writes a summary table. Every action is
pinned to a full commit SHA. Run locally with:

```powershell
./tools/Invoke-Tests.ps1     # Pester with coverage
./tools/Invoke-Lint.ps1      # PSScriptAnalyzer
```

```bash
python -m pip install -r requirements-dev.txt && python -m pytest
```

The test stubs in `tests/Stubs/ExternalCommands.ps1` replace the real Graph,
Exchange and AD cmdlets even on a machine where those modules are installed,
so running the tests cannot change a real tenant.

## Limits

Read these before relying on anything here.

- **Mocked tenant.** The Graph, Exchange Online and AD functions have been
  tested only against mocks that check which cmdlets are called and with what
  arguments. They have not been run against a production tenant. Before using
  them for real, run them in a test tenant (a Microsoft 365 developer tenant
  works) with `-WhatIf`, then on one test user.
- **The tickets are illustrations.** The company (Contoso Logistics), people,
  phone numbers and ticket numbers are fictional. The runs of the module
  described in tickets show how it is meant to be used, not production
  history.
- **Windows device checks** are unit-tested with fixtures, and a live smoke
  test runs on the CI Windows runner; they have not been run on managed
  company laptops.
  `Get-HotFix` gives an approximate "last update" date; BitLocker status
  needs an elevated session.
- **Intune JSON** uses the classic templates (device restrictions, endpoint
  protection), not the newer Settings Catalog, and has not been imported into
  a tenant from this repository. See [intune/README.md](intune/README.md).
- **Redaction** in `supportdiag` lowers the risk of sharing logs; it is
  pattern-based and cannot guarantee a log is free of personal data.
- Synced (on-prem) groups, dynamic groups and role-assignable groups cannot be
  changed through Graph membership calls; those steps will show as Failed and
  need to be handled in AD or by L2.

## Repository layout

```text
src/SupportOps/          PowerShell module (Public/, Private/, Config/)
tests/                   Pester tests, stubs and fixtures
python/supportdiag/      Linux/macOS diagnostics and log collector
python/tests/            pytest
intune/                  Intune policy JSON and baseline requirements
docs/itsm/               Tickets, KB articles, templates, ITIL 4 mapping
docs/images/             Report screenshot and its HTML source
tools/                   Test, lint and screenshot helpers
.github/                 CI workflow and Dependabot
```

## Licence

MIT. See [LICENSE](LICENSE). Security issues: see [SECURITY.md](SECURITY.md).
