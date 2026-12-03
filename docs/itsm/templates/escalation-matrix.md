# Escalation matrix

Two kinds of escalation, used together:

- **Functional:** the ticket moves to the team with the skills or access to fix
  it. The desk keeps ownership of the customer and the updates.
- **Hierarchical:** a manager is told because the SLA, the impact or the
  customer situation needs a decision (more people, a supplier, a business
  call).

## Functional escalation: who fixes what

| Area | L1 service desk does | Escalate to | When | Hand over with |
| --- | --- | --- | --- | --- |
| Accounts and MFA | Unlocks, password resets after identity check, MFA re-registration, TAP | Identity (L2 infrastructure) | Conditional Access blocks, sync errors, admin roles, anything needing a policy change | User, error code from sign-in logs, correlation ID, time |
| Joiners, movers, leavers | Runs `New-SOUser`, `Set-SOUserMove`, `Disable-SOUserLeaver` (with `-WhatIf` first) | Identity | A step returns Failed and the fix is outside the desk's rights; licence purchase | Result object and audit log lines |
| Laptops (Windows) | `Get-SODeviceHealth`, restart, Company Portal sync, re-add printer, Outlook profile | Desktop L2 | Reimage, BitLocker key not in Intune, hardware fault, driver issues, compliance not recovering after sync | Health report (HTML/JSON), Intune device name, steps tried |
| Network and VPN | `Test-SOConnectivity`, KB-002 steps | Network | Diagnosis points beyond the user's own network; several users or a site | Connectivity result, location, time, public IP if known |
| Printing | Re-add queue (KB-004), clear the user's own jobs | Desktop L2 | Queue errors for several users, driver problems | Queue name, error, users affected |
| Microsoft 365 services | Check Service health in the admin centre, workaround | Identity / Messaging, and Microsoft support via L2 | Tenant-wide fault not explained by an advisory | Advisory ID, affected users, examples |
| Security | Containment runbook: reset password, revoke sessions, check methods and inbox rules | Security on-call | **Always**, immediately, for suspected compromise, malware, lost or stolen device, data sent to the wrong person | Message ID, user, times, what the desk already did |
| Intune compliance | Explain the reason, sync, restart | Desktop L2 | More than 5 devices with the same reason (possible known error, see KE-031 in TKT-007) | Reason text, device count |
| On-prem AD / warehouse | Unlock, reset, stale-object report | Infrastructure | Group Policy, replication, server issues | DC used, timestamps |

## Hierarchical escalation: who to tell

| Trigger | Tell | How |
| --- | --- | --- |
| Any P1, or a P2 affecting a whole team | Service desk lead (declares or rejects major incident) | Phone, then Teams |
| 75 % of resolution target passed, no fix in sight | Service desk lead | Teams message with ticket link |
| P1 not restored within 2 hours | IT manager | Phone |
| Security incident confirmed | Security lead, IT manager; DPO if personal data may be involved | Phone; security decides on further reporting |
| Customer complaint or VIP dissatisfaction | Service desk lead | Same day |
| Supplier not meeting their SLA | Service desk lead, then supplier manager | Email with supplier ticket reference |

## Contact routes (fictional)

| Team | Business hours | Out of hours |
| --- | --- | --- |
| Service desk | +44 20 7946 0000, `servicedesk@contoso.co.uk` | On-call number on ID cards (P1/P2 only) |
| Desktop L2 / Identity / Network | Teams channel "IT-L2" | Via on-call engineer |
| Security on-call | +44 20 7946 0999 | Same, 24x7 |

## Rules

- Escalating does not end the desk's job: the desk keeps the customer
  informed until the ticket is resolved.
- Every escalation includes what was checked and ruled out, so the next team
  does not start again.
- Never escalate by personal chat only; the ticket must show who has it.
