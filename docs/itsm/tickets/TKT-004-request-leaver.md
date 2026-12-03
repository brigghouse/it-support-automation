# TKT-004 · Service request · Leaver: Tom Reed, Finance (same-day exit)

| Field | Value |
| --- | --- |
| Type | Service request (catalogue item: Leaver, immediate) |
| Opened | Wed 2 Dec 2026, 14:05 UK (phone from HR, followed by the HR form) |
| Requester | Hannah Price, HR Advisor |
| Approver | HR (leaver requests are approved by HR by definition) |
| Leaving time | Today, 15:00 (end of a meeting with HR) |
| Service | Leaver process: Microsoft 365, laptop, building access |
| Priority | Fulfilment target "access removed by the leaving time". Treated as time-critical |
| SLA | Access removed 15:01: met |
| Assigned | Service Desk L1 |
| Linked | Automation: `Disable-SOUserLeaver` (src/SupportOps/Public/Disable-SOUserLeaver.ps1) |

## Request

- Tom Reed leaves today. HR asks that access ends at 15:00 while he is in a
  meeting with HR, without warning beforehand.
- Mailbox: line manager Sarah Khan to have access for 90 days, auto-reply
  pointing to her.
- OneDrive: transfer to the manager (standard 30-day retention applies).
- Laptop LDN-LT-0297 and phone to be returned to HR in the meeting.

## Work notes (internal)

| Time | Note |
| --- | --- |
| 14:05 | HR phoned. Verified the caller by calling back the HR team number in the directory and checking the request was also submitted through the HR form (TKT-004 created from the form at 14:07). Treated as **confidential**: ticket restricted to the desk lead and me; no mention in team channels. |
| 14:20 | Dry run at 14:20: `Disable-SOUserLeaver -Identity tom.reed@contoso.co.uk -TicketId TKT-004 -DelegateMailboxTo sarah.khan@contoso.co.uk -WhatIf`. Plan: 8 groups, 2 licences (SPB, POWER_BI_PRO). Mailbox 18 GB, no litigation hold, so a shared mailbox without a licence is fine (limit 50 GB). |
| 14:58 | HR messaged "go". |
| 15:00 | Ran with `-SnapshotPath \\fs01\it$\leavers -Confirm:$false`. Status Completed: sign-in blocked, sessions revoked, mailbox converted to shared and hidden from the address list, auto-reply set, Full Access for Sarah, 8 groups removed, licences removed (only after the shared conversion succeeded). Snapshot of groups and licences saved in case HR reverses the decision. |
| 15:01 | Confirmed in Entra sign-in logs: next token refresh from his phone failed with "account disabled". Told HR. |
| 15:05 | Intune: laptop and phone handed in by HR. Laptop wiped with Autopilot Reset after OneDrive transfer was confirmed; phone retired (company data removed). Building access card disabled by Facilities (their ticket FAC-221). |
| 15:30 | OneDrive access given to Sarah through the admin centre (deletion in 30 days per retention policy, she has been told). |
| 15:40 | Resolved. Audit log entries (JSON lines) attached to the ticket. |

## Customer communication

### English (sent to HR and the line manager)

> **Subject:** [TKT-004] Leaver completed: Tom Reed
>
> Hi Hannah, hi Sarah,
>
> Tom's access was removed at 15:00 as agreed.
>
> - He can no longer sign in, and he was signed out of every device.
> - His mailbox is now a shared mailbox. Sarah, it will appear in your Outlook
>   within about an hour; you have access for 90 days. Emails sent to Tom get
>   an automatic reply asking people to contact you.
> - Sarah also has access to his OneDrive files. Please copy anything the
>   team needs within 30 days; after that they are deleted.
> - The laptop and phone handed back today have been wiped.
>
> If HR's decision changes, we kept a record of his access and can restore it
> the same day.
>
> Kind regards,
> Service Desk

### Español

> **Asunto:** [TKT-004] Baja completada: Tom Reed
>
> Hola Hannah, hola Sarah:
>
> El acceso de Tom se retiró a las 15:00, tal como acordamos.
>
> - Ya no puede iniciar sesión y se han cerrado sus sesiones en todos los
>   dispositivos.
> - Su buzón es ahora un buzón compartido. Sarah, aparecerá en tu Outlook en
>   aproximadamente una hora y tendrás acceso durante 90 días. Los correos
>   enviados a Tom reciben una respuesta automática que indica contactar
>   contigo.
> - Sarah también tiene acceso a sus archivos de OneDrive. Copia lo que el
>   equipo necesite en los próximos 30 días; después se eliminarán.
> - El portátil y el móvil devueltos hoy se han borrado.
>
> Si RR. HH. cambia su decisión, guardamos un registro de sus permisos y
> podemos restaurarlos el mismo día.
>
> Un saludo,
> Service Desk

## Resolution

Leaver completed at the agreed time with `Disable-SOUserLeaver`. Data
preserved (shared mailbox, OneDrive retention), access snapshot kept, devices
wiped. Calendar reminder set for day 90 to remove the manager's mailbox
access (child task TKT-004-1).
