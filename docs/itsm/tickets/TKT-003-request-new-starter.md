# TKT-003 · Service request · New starter: Priya Shah, Finance

| Field | Value |
| --- | --- |
| Type | Service request (catalogue item: New starter) |
| Opened | Mon 30 Nov 2026, 10:15 UK (HR onboarding form) |
| Requester | Hannah Price, HR Advisor |
| Approver | Sarah Khan, Finance Manager (line manager), approved 30 Nov 11:02 |
| Start date | Mon 7 Dec 2026, 09:00 London |
| Service | Joiner process: Microsoft 365 account, licences, laptop |
| Priority | Not prioritised by matrix: fulfilment target "ready by 09:00 on start date" |
| SLA | 5 business days' notice received (5): met. Ready by Fri 4 Dec 15:40: met |
| Assigned | Service Desk L1 (account), Desktop L2 (laptop) |
| Linked | Automation: `New-SOUser` (src/SupportOps/Public/New-SOUser.ps1) |

## Request (from the HR form)

| Field | Value |
| --- | --- |
| Name | Priya Shah |
| Department / title | Finance / Accounts Assistant |
| Manager | `sarah.khan@contoso.co.uk` |
| Location | London, hybrid (2 days home) |
| Employee ID | E1042 |
| Equipment | Standard laptop, headset, second screen at desk 3.14 |
| Extra access | Sage (via department group), Finance SharePoint |

## Work notes (internal)

| Time | Note |
| --- | --- |
| 30 Nov 11:10 | Manager approval received. Extra access matches the Finance standard set, so no separate approvals needed. |
| 30 Nov 11:20 | Dry run: `Import-Csv priya.csv \| New-SOUser -Domain contoso.co.uk -TicketId TKT-003 -WhatIf`. Plan: UPN `priya.shah@contoso.co.uk`, 6 groups (3 all-staff, 3 Finance), licences SPB + POWER_BI_PRO. All groups found in the tenant. |
| 30 Nov 11:22 | Licence check from the dry run: SPB 291/300 used, POWER_BI_PRO 24/25. **Only one Power BI licence left** and two Finance starters this month. Told the Finance Manager and raised purchase request PR-0412 for 5 more; Priya gets the last one. |
| 1 Dec 09:30 | Ran for real with `-VaultName HelpdeskVault`. Result: Completed, 10 steps Done. Temporary password stored in the vault entry `TempCredential-priya.shah@contoso.co.uk`; nothing written to the ticket or the audit log. |
| 1 Dec 09:35 | Laptop LDN-LT-0512 registered to Autopilot with group tag `FIN`. Assigned to Priya in Intune so she sees "Welcome, Priya" at first boot. Handed to Desktop L2 for pre-provisioning. |
| 3 Dec 14:00 | L2: pre-provisioning done, device compliant, BitLocker on. Labelled and stored in the build room. |
| 4 Dec 15:40 | Welcome pack sent to the manager (not to Priya's personal email): first-day steps, MFA setup guide (KB-001), how to reach the desk. Manager will collect the temporary password from the vault on the first morning and give it to Priya in person. |
| 7 Dec 09:25 | First-day call: Priya signed in, changed password, registered Authenticator and a backup phone method. Teams test call fine. Resolved. |
| 9 Dec | No issues reported. Closed. |

## Customer communication

### English (sent to the line manager)

> **Subject:** [TKT-003] Priya Shah: everything is ready for Monday
>
> Hi Sarah,
>
> Priya's account and laptop are ready for her start on Monday 7 December.
>
> - **Laptop:** in the build room, labelled with her name. It will take about
>   10 minutes to finish setting up when she first signs in, so please plan
>   for that.
> - **Sign-in:** her username is `priya.shah@contoso.co.uk`. Her first-day
>   password is in the HelpdeskVault entry shared with you. Please give it
>   to her in person on Monday; she will be asked to change it straight away.
> - **Access:** email, Teams, Finance SharePoint, Sage and Power BI.
> - **Security setup:** she will be asked to set up Microsoft Authenticator on
>   her phone. The guide is attached (KB-001).
>
> One thing to know: that was the last Power BI licence. We have raised a
> purchase request for more so your second starter in January is covered.
>
> I will call Priya at 09:15 on Monday to check everything works.
>
> Kind regards,
> Service Desk

### Español

> **Asunto:** [TKT-003] Priya Shah: todo listo para el lunes
>
> Hola Sarah:
>
> La cuenta y el portátil de Priya están listos para su incorporación el
> lunes 7 de diciembre.
>
> - **Portátil:** en la sala de preparación, con su nombre. La primera vez que
>   inicie sesión tardará unos 10 minutos en terminar la configuración.
> - **Acceso:** su usuario es `priya.shah@contoso.co.uk`. La contraseña del
>   primer día está en la entrada de HelpdeskVault compartida contigo. Por
>   favor, dásela en persona el lunes; tendrá que cambiarla al momento.
> - **Permisos:** correo, Teams, SharePoint de Finanzas, Sage y Power BI.
> - **Seguridad:** se le pedirá configurar Microsoft Authenticator en su
>   móvil. Adjuntamos la guía (KB-001).
>
> Ten en cuenta que era la última licencia de Power BI. Hemos pedido más para
> que tu próxima incorporación en enero esté cubierta.
>
> La llamaré el lunes a las 09:15 para comprobar que todo funciona.
>
> Un saludo,
> Service Desk

## Resolution

Account created by `New-SOUser` after a `-WhatIf` dry run; licence shortage
spotted during the dry run and escalated before it caused a delay; laptop
pre-provisioned with Autopilot; credential handed over through the vault and
in person, never by email.
