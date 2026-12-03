# ITIL 4 practice mapping

Where each ITIL 4 practice that a service desk engineer works in day to day
is shown in this repository. The names are the ITIL 4 practice names; the
right-hand columns point to the artefact and say what it shows. This is my
own mapping of my own work, not an accredited course or exam.

| ITIL 4 practice | Artefact in this repo | What it shows |
| --- | --- | --- |
| Service desk | [Tickets](tickets/), [shift handover](templates/shift-handover-template.md) | Single point of contact; bilingual customer messages; ownership kept after escalation; handover so nothing is dropped |
| Incident management | [TKT-001](tickets/TKT-001-incident-mfa-new-phone.md), [TKT-002](tickets/TKT-002-incident-vpn-hotel-wifi.md), [TKT-005](tickets/TKT-005-incident-finance-printer.md), [TKT-008](tickets/TKT-008-incident-bitlocker-recovery.md), [priority matrix](priority-matrix.md) | Priority from impact × urgency; SLA tracking; workaround first, fix second; related contacts linked to one ticket |
| Major incident (part of incident management) | [TKT-006](tickets/TKT-006-major-incident-device-compliance.md), [comms template](templates/major-incident-comms-template.md) | Declaration criteria, roles, timed updates, emergency change, review |
| Problem management | [TKT-007](tickets/TKT-007-problem-defender-updates-blocked.md) | Reactive problem from a major incident; 5 whys; known error with workaround; preventive actions with owners and verification |
| Service request management | [TKT-003](tickets/TKT-003-request-new-starter.md), [TKT-004](tickets/TKT-004-request-leaver.md), `New-SOUser`, `Disable-SOUserLeaver`, `Set-SOUserMove` | Catalogue items with lead times; approvals; repeatable fulfilment through tested automation |
| Change enablement | [TKT-009](tickets/TKT-009-standard-change-stale-accounts.md), ECHG-0019 in TKT-006, `-WhatIf`/`-Confirm` on every changing function | Standard change model with risk, backout and approval; emergency change; dry runs before real changes |
| Knowledge management | [KB articles](kb/) (8 English, 4 Spanish), KB links on every ticket, KE-031 in TKT-007 | Customer-facing how-tos written from real ticket patterns; known errors for the desk |
| Information security management | `Reset-SOADPassword -IdentityVerifiedBy`, audit trail that refuses secrets, [TKT-010](tickets/TKT-010-incident-phishing-credentials.md), [KB-008](kb/KB-008-report-phishing.md), log redaction in `python/supportdiag` | Identity checks before resets; containment runbook; no credentials in logs or tickets; user-friendly reporting culture |
| Service level management | [Priority matrix and SLA targets](priority-matrix.md), SLA line on every ticket | Response, update and resolution targets; clock-stop rules; met/breached recorded |
| IT asset management | `Get-SOStaleADObject`, leaver device return in TKT-004, Autopilot registration in TKT-003 | Finding unused accounts and devices; device lifecycle at join and leave |
| Monitoring and event management | Action 3 in TKT-007 (signature-age alert), `Get-SODeviceHealth` checks | Turning a silent failure into an alert; proactive health checks |
| Deployment management | [Intune policies as code](../../intune/), CI baseline test | Configuration kept in version control and tested before deployment |
| Service configuration management | Department map (`src/SupportOps/Config/department-map.json`), Intune JSON | The approved configuration is written down and reviewable |
| Relationship management | Manager and HR messages in TKT-003, TKT-004; all-staff review summary in TKT-007 | Keeping stakeholders informed in their terms |
| Continual improvement | "Follow-up" sections in tickets (IMP-014, CHG review notes), problem actions | Small improvements raised from everyday tickets |

## Guiding principles in practice

| Principle | Example |
| --- | --- |
| Focus on value | Workaround for Finance in 25 minutes (TKT-005) before the root fix |
| Start where you are | Automation wraps the existing Graph/AD tools rather than replacing them |
| Progress iteratively with feedback | `-WhatIf` dry run, then real run, then verification, for every JML action |
| Collaborate and promote visibility | Escalations carry what was ruled out; all-staff summary after the problem was closed |
| Think and work holistically | Leaver process covers identity, mailbox, files, devices and building access |
| Keep it simple and practical | KB articles in plain language with numbered steps |
| Optimise and automate | Repetitive JML and triage steps automated, with tests, after the manual process was understood |
