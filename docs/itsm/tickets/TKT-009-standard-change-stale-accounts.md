# TKT-009 · Standard change · Monthly disable of stale AD accounts and computers

| Field | Value |
| --- | --- |
| Type | Change: **standard** (pre-approved change model SCM-07) |
| Raised | Tue 1 Dec 2026 by the service desk |
| Change model | SCM-07 "Monthly stale-object clean-up", approved by CAB on 3 Mar 2026; reviewed every 6 months (last review 2 Sep 2026) |
| Scheduled | Thu 3 Dec 2026, 12:30–13:00 UK |
| Implementer | Service desk (L1, with the SupportOps module) |
| Checker | Infrastructure engineer (four-eyes check of the list before step 4) |
| Services affected | On-prem AD (domain `contoso.local`): user and computer objects only |
| Risk | Low (assessment below) |
| Result | **Successful**: 4 objects disabled; 0 rollbacks needed |

## Why this change exists

Enabled accounts nobody uses are a security risk (they can be taken over
without anyone noticing) and they distort licence and asset counts. Every
month the desk disables AD objects with no logon for 90 days, after their
owners have had a chance to object. Disabling (not deleting) keeps it fully
reversible; deletion happens 90 days later under a separate change model.

## Scope

- Enabled users and computers in `OU=Staff` and `OU=Workstations`, with no
  logon for 90+ days (`lastLogonTimestamp`), or never logged on and created
  more than 90 days ago.
- **Out of scope:** service accounts (`svc_*`), break-glass accounts,
  anything in `OU=Servers`, accounts of staff on recorded long-term leave
  (HR list).

## Risk assessment

| Risk | Likelihood | Impact | Control |
| --- | --- | --- | --- |
| Disabling an account still in use (long leave, part-time, secondment) | Low | Medium | HR leave list cross-check; owners notified 5 days before; four-eyes review |
| Disabling a service account and breaking a system | Low | High | Excluded by name pattern and OU; checker confirms none in the list |
| Disabling a computer that is off but needed (spare pool) | Medium | Low | Spare-pool laptops kept in `OU=Spares` (out of scope) |
| lastLogonTimestamp is up to 14 days behind | Certain | Low | 90-day threshold is far above the lag |

Overall: **Low**. Fits the standard change model.

## Implementation plan

1. **(T-5 days, 26 Nov)** Run the report and send it to owners and HR:
   `Get-SOStaleADObject -ObjectType All -DaysInactive 90 -SearchBase 'OU=Staff,DC=contoso,DC=local' -ReportPath .\stale-2026-12.html`
   (repeated for `OU=Workstations`). 5 objects listed.
2. Owners have until 1 Dec to object. One objection: `MAD-LT-0099` is a spare
   kept in a drawer in Madrid. Removed from the list and moved to `OU=Spares`.
3. **(3 Dec 12:30)** Re-run the report to catch anything that logged on since.
   4 objects. Export the list to `stale-2026-12-final.csv`.
4. Checker reviews the CSV against the HR leave list and the exclusions.
   Approved 12:36.
5. For each object: disable, write "Disabled TKT-009 2026-12-03 (stale 90d)"
   to the description, and move to `OU=Disabled`. (Separate script, logged;
   the report function itself never changes anything.)
6. Save the CSV and the run log to the change record.

## Backout plan

For any object (or all of them), within 15 minutes:

1. Move the object back to its original OU (recorded in the CSV
   `DistinguishedName` column).
2. Enable it (`Enable-ADAccount`) and clear the description note.
3. Computers: if the device lost its trust relationship, rejoin is not
   needed when re-enabled within the machine password age; otherwise L2
   rejoins it.

Trigger: any user or owner reports a lost access caused by this change. The
desk can back out a single object without a new change.

## Verification

- `Get-ADUser`/`Get-ADComputer` shows the 4 objects disabled in
  `OU=Disabled`. Done 12:52.
- Re-ran `Get-SOStaleADObject`: 0 results in scope. Done 12:54.
- No related contacts in the 48 hours after the change.

## Approval

Pre-approved by the change model (SCM-07). Logged in the change schedule so
the CAB sees it. The four-eyes check at step 4 is the only approval needed at
run time.

## Communication to owners (T-5 days)

### English (sent to managers of listed users and the asset owner for computers)

> **Subject:** [TKT-009] Unused accounts and computers to be disabled on 3 December
>
> Hello,
>
> As part of our monthly security check, the items below have not been used
> for more than 90 days and will be **disabled** (not deleted) on Thursday
> 3 December at 12:30:
>
> (list)
>
> If any of these is still needed, for example someone on long leave, just
> reply to this email by Tuesday 1 December and we will leave it alone. If
> something is disabled by mistake, we can turn it back on within 15 minutes.
>
> Thank you,
> Service Desk

### Español (sent to Madrid managers)

> **Asunto:** [TKT-009] Cuentas y equipos sin uso que se desactivarán el 3 de diciembre
>
> Hola:
>
> Dentro de nuestra revisión mensual de seguridad, los elementos siguientes
> llevan más de 90 días sin usarse y se **desactivarán** (no se eliminarán)
> el jueves 3 de diciembre a las 13:30, hora de Madrid:
>
> (lista)
>
> Si alguno sigue siendo necesario, por ejemplo de alguien de baja larga,
> responde a este correo antes del martes 1 de diciembre y no lo tocaremos. Si
> desactivamos algo por error, podemos reactivarlo en 15 minutos.
>
> Gracias,
> Service Desk
