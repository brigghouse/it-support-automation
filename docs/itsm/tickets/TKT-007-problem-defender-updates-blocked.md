# TKT-007 · Problem · Defender signature updates blocked by web-filter change

| Field | Value |
| --- | --- |
| Type | Problem (reactive, raised from major incident TKT-006) |
| Opened | Mon 23 Nov 2026, 12:15 UK |
| Problem owner | Infrastructure team lead |
| Analyst | Service desk (me), with L2 endpoint and the firewall engineer |
| Related incidents | TKT-006 (major incident), plus 41 linked contacts |
| Status | Known error recorded 24 Nov; **closed 9 Dec** after all actions were verified |
| Known error | KE-031 (see below) |
| Priority | High: caused a P1; could recur with any web-filter change |

## Problem statement

On Mon 23 Nov about 140 Windows laptops were blocked from Microsoft 365 for
up to three hours, because they could not download Microsoft Defender
security intelligence (signature) updates for ten days and became
non-compliant when the 72-hour grace period ended.

## Investigation

Evidence gathered:

- Intune compliance reports: all 142 failures were the setting
  `signatureOutOfDate` (see `intune/compliance/windows-compliance-baseline.json`).
- Device health reports (`Get-SODeviceHealth`) from 5 sample laptops:
  signatures 9 to 10 days old; `Update-MpSignature` error 0x80072EE2 (timeout).
- Web filter logs: requests to the Defender update endpoints from office and
  VPN egress IPs blocked from Fri 13 Nov 16:40 under the category
  "Software downloads", after change CHG-0391.
- CHG-0391 was a normal change approved by CAB to block unapproved software
  downloads. Its test plan was "browse to three download sites and check they
  are blocked". It did not list Microsoft update endpoints as an exception.
- Laptops working from home **without** VPN kept updating, which is why
  about 60 laptops were not affected.

## Root-cause analysis: 5 whys

1. **Why were users blocked?** Conditional Access requires a compliant device,
   and the laptops became non-compliant.
2. **Why were they non-compliant?** The compliance policy requires up-to-date
   Defender signatures. Defender marks signatures out of date after 7 days
   (20 Nov), and the 72-hour grace period then ran out on Monday morning.
3. **Why were the signatures out of date?** From Fri 13 Nov 16:40 the web filter
   blocked the Defender update endpoints for traffic from the offices and the
   VPN.
4. **Why did the web filter block them?** CHG-0391 changed the "Software
   downloads" category to Block, and the Microsoft update endpoints sit in that
   category; no exception existed.
5. **Why was this not caught?** The change's impact assessment and test plan
   covered only websites people browse to, not services that devices call
   in the background; and nothing alerts us when many devices stop updating
   signatures. The first signal was users being blocked ten days later.

**Root cause:** the change process for network filtering does not check
background device services (update, licensing, telemetry endpoints), and
there is no monitoring of fleet-wide signature age, so a silent failure
reached users only when the compliance grace period ran out.

**Contributing factors:** the change went live on a Friday afternoon; the
7-day signature threshold plus the 72-hour grace period hid the failure for
ten days and made the impact land on a Monday morning.

## Known error (KE-031)

| Field | Value |
| --- | --- |
| Symptom | "Device does not meet compliance requirements"; Intune reason "security intelligence up to date"; `Update-MpSignature` 0x80072EE2 |
| Cause | Defender update endpoints blocked at the web filter or proxy |
| Workaround | Check the web-filter/proxy logs for Microsoft update endpoints. If blocked, raise an emergency change; while it is fixed, the grace period on the compliance policy may be extended with security approval. Users: Company Portal > Sync, then restart |
| Used by the desk | Linked from the escalation matrix (endpoint section) |

## Permanent fixes and preventive actions

| # | Action | Owner | Due | Status |
| --- | --- | --- | --- | --- |
| 1 | Web filter: allow-list Microsoft Defender, Windows Update and Intune endpoints *above* all category rules, using Microsoft's published endpoint list | Network | 27 Nov | Done |
| 2 | Change template for firewall, proxy and web-filter changes: new mandatory question "Which device background services could this affect?" with a checklist | Change manager | 4 Dec | Done |
| 3 | Daily Intune report: alert the desk if more than 5 % of Windows devices have signatures older than 2 days | L2 endpoint | 4 Dec | Done |
| 4 | Change policy: no network-filtering changes after 14:00 on Fridays unless emergency | IT manager | 27 Nov | Done |
| 5 | Add "Defender signatures" and "Windows Update" to the device health checks first-line runs on compliance calls (already in `Get-SODeviceHealth`) and to KB for the desk | Service desk | 30 Nov | Done |
| 6 | Run a test laptop on the office network through the web filter after every filter change, and check `Update-MpSignature` | Network | 4 Dec | Done |

## Verification and closure

- 7 Dec: a planned web-filter change (CHG-0402) used the new template; the test
  laptop confirmed Defender updates still worked.
- Alert from action 3 tested by blocking one test laptop: alert raised in 26
  hours.
- No recurrence in two weeks. Problem closed 9 Dec by the problem owner.

## Customer-facing summary (sent to all staff with the review, 10 Dec)

### English

> **What we changed after the laptop access problem on 23 November**
>
> On 23 November many laptops were blocked from Microsoft 365 for part of the
> morning. A change to our web filter had stopped laptops downloading antivirus
> updates, and our security rules then (correctly) blocked them.
>
> We have now: made sure security updates can never be blocked by the filter;
> added a check for this to every future filter change; and set up an alert so
> we hear about missed updates days before they could affect you.
>
> Thank you again for your patience that morning.

### Español

> **Qué hemos cambiado tras el problema de acceso del 23 de noviembre**
>
> El 23 de noviembre muchos portátiles no pudieron acceder a Microsoft 365
> durante parte de la mañana. Un cambio en nuestro filtro web impidió que los
> portátiles descargaran las actualizaciones del antivirus y, después,
> nuestras reglas de seguridad los bloquearon (como deben hacer).
>
> Ahora: las actualizaciones de seguridad no pueden quedar bloqueadas por el
> filtro; cada cambio futuro del filtro incluye esta comprobación; y una
> alerta nos avisa de actualizaciones pendientes días antes de que puedan
> afectarte.
>
> Gracias de nuevo por tu paciencia aquella mañana.
