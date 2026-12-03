# TKT-005 · Incident · Finance cannot print at month end

| Field | Value |
| --- | --- |
| Type | Incident |
| Opened | Mon 30 Nov 2026, 08:47 UK (phone, then 3 more calls) |
| Caller | Sarah Khan, Finance Manager (plus 3 other Finance users) |
| Service / CI | Printing / print queue `LDN-FIN-MFP01` on print server LDN-PRT01 |
| Category | Hardware > Printing |
| Impact | Medium: the Finance team (9 users) |
| Urgency | High: month-end supplier cheques and remittances must go out today |
| Priority | **P2** (Medium × High) |
| SLA | Response 30 min: met (4 min). Updates every 2 h: met. Resolution 8 business hours: met (1 h 58 min) |
| Assigned | Service Desk L1 → Desktop L2 (functional escalation at 09:25) |
| Resolution code | Resolved: printer driver package reinstalled on print server |
| Knowledge | [KB-004 Add or re-add an office printer](../kb/KB-004-printer-mapping.md) |
| Linked | Change CHG-0388 (Windows updates on print server, Sun 29 Nov) |

## Description (as reported)

> "Nothing prints from Finance. Jobs sit in the queue with 'Error - Printing'.
> We have the supplier run today."

## Work notes (internal)

| Time | Note |
| --- | --- |
| 08:47 | First call. Took the ticket; 3 more calls by 08:55 from Finance, linked as related to this one (not separate tickets). P2. |
| 08:51 | Quick checks: printer shows Ready on its panel, prints its own configuration page, pings from my PC. So the device and the network are fine. |
| 08:55 | Other floors' printers on the same print server work. Only `LDN-FIN-MFP01` affected. That queue uses a different (vendor PCL6) driver to the others. |
| 08:58 | Recent changes: CHG-0388 installed the November Windows updates on LDN-PRT01 overnight on Sunday. Likely related. |
| 09:05 | **Workaround** given to the team: add the 2nd-floor printer `LDN-2F-MFP02` (same model family, universal driver) using KB-004. Walked Sarah through it; cheque stationery moved to that printer's bypass tray by the office manager. Finance printing again at 09:12. |
| 09:10 | Update sent to Finance (below). |
| 09:25 | Escalated to Desktop L2 (functional escalation) with: symptoms, what was ruled out, the change reference, the driver name. Print server is L2's. |
| 10:20 | L2: Event log on LDN-PRT01 shows PrintService error 372 for this driver after the update. Removed and reinstalled the vendor driver package from the approved driver store, restarted the spooler out of peak use (Finance agreed to a 2-minute stop). Test page OK. |
| 10:35 | Asked Finance to send one test job each to `LDN-FIN-MFP01`. All printed. Told them they can keep the 2F printer added as a backup. |
| 10:45 | Resolved. Customer confirmed 10:48. |
| 10:50 | Raised with the change manager: CHG-0388 post-implementation review should have included a test page from every queue. |

## Customer communication

### English (sent, 09:10)

> **Subject:** [TKT-005] Finance printing: workaround in place, fix in progress
>
> Hi all,
>
> We know the Finance printer is not printing, and we know today's supplier
> run is time-critical.
>
> **What to do now:** please print to the 2nd-floor printer
> `LDN-2F-MFP02`. If it is not in your list, follow KB-004 or call us and we
> will add it with you (2 minutes). The cheque stationery is now in its bypass
> tray.
>
> **What we are doing:** the problem is with the print server software for the
> Finance printer, not the printer itself. Our second-line team is fixing it
> now. Next update by 11:10, or sooner if it is fixed.
>
> Sorry for the disruption on a busy day.
>
> Service Desk

### English (sent, 10:45)

> **Subject:** [TKT-005] Resolved: Finance printer working again
>
> Hi all,
>
> The Finance printer is working again. The cause was a driver problem on the
> print server after last night's updates; we reinstalled the driver and
> tested it with you.
>
> You can keep the 2nd-floor printer in your list as a backup. We are also
> changing our update checks so a test page is printed from every printer
> after server updates.
>
> Thank you for your patience this morning.
>
> Service Desk

### Español (template version of the 09:10 update)

> **Asunto:** [TKT-005] Impresión de Finanzas: solución temporal disponible
>
> Hola a todos:
>
> Sabemos que la impresora de Finanzas no imprime y que el pago a proveedores
> de hoy es urgente.
>
> **Qué hacer ahora:** imprimid en la impresora de la 2.ª planta
> `LDN-2F-MFP02`. Si no aparece en vuestra lista, seguid el artículo KB-004 o
> llamadnos y la añadimos con vosotros (2 minutos). Los talones están ya en su
> bandeja manual.
>
> **Qué estamos haciendo:** el problema está en el software del servidor de
> impresión, no en la impresora. Nuestro equipo de segundo nivel lo está
> corrigiendo. Próxima actualización antes de las 11:10.
>
> Disculpad las molestias en un día tan intenso.
>
> Service Desk

## Resolution

Vendor driver package for `LDN-FIN-MFP01` broken by the November updates on
the print server; reinstalled from the approved driver store by L2. Workaround
(alternative printer) restored printing 25 minutes after the first call.

## Follow-up

- Feedback to CHG-0388 review: add "test page from each print queue" to the
  print server patching checklist. Accepted by the change manager.
