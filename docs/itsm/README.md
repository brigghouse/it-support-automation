# Service management evidence (ITIL 4)

Worked examples of the service desk side of the job, written as they would be
in a real ticketing tool. The company, people, phone numbers and ticket
numbers are fictional (Contoso Logistics: London and Madrid offices, about 300
staff, Microsoft 365 and Intune).

| Folder / file | Contents |
| --- | --- |
| [priority-matrix.md](priority-matrix.md) | Impact and urgency definitions, the matrix, SLA targets |
| [tickets/](tickets/) | 10 worked tickets: incidents, requests, a major incident, a problem, a standard change |
| [kb/](kb/) | 8 customer-facing knowledge articles (4 also in Spanish) |
| [templates/](templates/) | Escalation matrix, shift handover, major incident communications |
| [itil4-mapping.md](itil4-mapping.md) | ITIL 4 practice → where it is shown |

## Tickets

| Ticket | Type | Priority | Summary | KB |
| --- | --- | --- | --- | --- |
| [TKT-001](tickets/TKT-001-incident-mfa-new-phone.md) | Incident | P3 | New phone, cannot approve MFA (Madrid, Spanish) | KB-001 |
| [TKT-002](tickets/TKT-002-incident-vpn-hotel-wifi.md) | Incident | P4 | VPN fails on hotel Wi-Fi (captive portal) | KB-002 |
| [TKT-003](tickets/TKT-003-request-new-starter.md) | Service request | Catalogue | New starter, licence shortage caught in dry run | KB-001 |
| [TKT-004](tickets/TKT-004-request-leaver.md) | Service request | Catalogue | Same-day confidential leaver | - |
| [TKT-005](tickets/TKT-005-incident-finance-printer.md) | Incident | P2 | Finance printing down at month end | KB-004 |
| [TKT-006](tickets/TKT-006-major-incident-device-compliance.md) | Major incident | P1 | 140 laptops blocked by device compliance | - |
| [TKT-007](tickets/TKT-007-problem-defender-updates-blocked.md) | Problem | High | Root cause of TKT-006, 5 whys, known error | - |
| [TKT-008](tickets/TKT-008-incident-bitlocker-recovery.md) | Incident | P3 | BitLocker recovery after firmware update (Spanish) | KB-005 |
| [TKT-009](tickets/TKT-009-standard-change-stale-accounts.md) | Standard change | Low risk | Monthly disable of stale AD objects | - |
| [TKT-010](tickets/TKT-010-incident-phishing-credentials.md) | Security incident | P2 | Credentials entered on a phishing page | KB-008 |

## Conventions

- **Languages:** internal notes are in English (the desk's working language).
  Every customer message is written in English and Spanish; the one actually
  sent, in the customer's language, is marked *(sent)*.
- **Times** are UK time unless marked as Madrid time.
- **Identity checks** are recorded on every ticket that changes sign-in
  methods, passwords or recovery keys.
- **Automation references** (for example `New-SOUser`) point to the
  PowerShell module in `src/SupportOps`. The runs described here are
  illustrations: the module is tested against mocks, not a production tenant
  (see the main README, "Limits").
