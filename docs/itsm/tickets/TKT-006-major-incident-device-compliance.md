# TKT-006 · Major incident · Laptops blocked from Microsoft 365 ("device not compliant")

| Field | Value |
| --- | --- |
| Type | Incident, declared **major incident** at 09:24 |
| Opened | Mon 23 Nov 2026, 09:06 UK (first of 41 calls/chats in 30 minutes) |
| Service / CI | Microsoft 365 access on Windows laptops; Intune compliance; Conditional Access policy "CA03 Require compliant device" |
| Category | Access > Conditional Access |
| Impact | High: about 140 users, both offices |
| Urgency | High: no email, Teams or SharePoint on laptops; Monday morning |
| Priority | **P1** (High × High) |
| SLA | Response 15 min: met (3 min). Updates every 30 min: met (6 updates). Resolution 4 h: met (2 h 51 min to full service; workaround at 1 h 06 min) |
| Roles | Incident manager: service desk lead. Technical lead: L2 endpoint engineer. Communications: service desk (me). Security: on call for the emergency change |
| Problem | [TKT-007](TKT-007-problem-defender-updates-blocked.md) |
| Emergency change | ECHG-0019 (approved by the IT manager and the security lead at 09:52) |

## Description (as reported)

> "Outlook says 'You can't get there from here. Your device does not meet the
> compliance requirements'. It worked on Friday." Teams and the browser show
> the same message. Phones still work.

## Timeline (internal)

| Time (UK) | Event |
| --- | --- |
| 09:06 | First call. By 09:15 a dozen similar contacts. Desk lead told. |
| 09:18 | Intune: 142 Windows devices changed to **Not compliant** since 08:00. Reason on every one: "Microsoft Defender Antivirus security intelligence up to date: Not compliant". Phones and Macs unaffected. |
| 09:24 | Declared **major incident** (P1, more than 25 users, business-critical). Bridge opened in Teams (on phones). First communication sent (see below). Status page updated. |
| 09:30 | Technical lead: on affected laptops, `Update-MpSignature` fails with 0x80072EE2 (timeout). Device health reports show "Defender signatures: Fail, 9.7 days old". |
| 09:40 | Firewall team: on Fri 13 Nov a web-filter category change (CHG-0391) moved the Microsoft update endpoints used by Defender into a blocked category for the office and VPN egress. Laptops have not updated signatures since then. Defender reports signatures as out of date after 7 days (Fri 20 Nov evening); the compliance grace period (72 h) ran out this morning. |
| 09:52 | Emergency change ECHG-0019 approved: (1) roll back the web-filter category change; (2) as an immediate workaround, extend the grace period on the Windows compliance policy (it applies to the whole policy, so security reviewed the other settings first) while devices catch up. Security lead agreed: the risk is low because Defender engine and real-time protection are still running; only signatures are a few days old. |
| 10:12 | Grace period extended in the compliance policy. Devices re-check in when the user signs in again or when the desk triggers a sync. **Workaround live: users can work again** after "Sync" in the Company Portal or a restart. Communication sent. |
| 10:30 | Web-filter rollback done. `Update-MpSignature` succeeds on test laptops. |
| 11:00 | 118 of 142 devices compliant again. Remaining 24 are offline or not yet signed in. Desk calling users who reported the issue and have not recovered. |
| 11:57 | 139 of 142 compliant; 3 are powered-off laptops of staff on leave. Service restored. Grace period returned to the normal value (ECHG-0019 step 3). |
| 12:10 | Resolution communication sent. Major incident closed; problem record TKT-007 opened for the root cause. |

## Customer communication

All updates went by email to all staff, on the status page and as a Teams
announcement (visible on phones). Each update said what was happening, what to
do and when the next update would come. Template:
[major incident communication](../templates/major-incident-comms-template.md).

### English (sent, 09:24, update 1)

> **Subject:** [Major incident] Some laptops cannot open Outlook, Teams or SharePoint
>
> **What is happening:** since around 9:00 many Windows laptops are being
> blocked from Microsoft 365 with the message "your device does not meet
> compliance requirements". Phones and webmail on phones still work.
>
> **What you can do now:** use Outlook and Teams on your phone. Please do not
> restart repeatedly or reinstall anything; it will not help yet.
>
> **What we are doing:** our engineers have found the setting involved and are
> working on a fix now. You do not need to call the service desk to report it;
> we know.
>
> **Next update:** by 09:55.

### English (sent, 10:12, update 3)

> **Subject:** [Major incident] Update: how to get your laptop working again
>
> We have put a fix in place. To get working again:
>
> 1. On your laptop, open **Company Portal**, select **Settings**, then
>    **Sync**. Wait 2 minutes.
> 2. Close and reopen Outlook and Teams.
> 3. If it still does not work, restart the laptop.
>
> If you are still blocked after a restart, reply to this email or call the
> desk and we will help you directly. Next update by 11:00.

### English (sent, 12:10, resolution)

> **Subject:** [Resolved] Laptop access to Microsoft 365
>
> Access to Microsoft 365 from laptops is back to normal for everyone who has
> signed in today.
>
> **What happened:** a web-filter change ten days ago blocked the address
> laptops use to download antivirus updates. Once the updates were more than a
> week old the laptops' security check failed, and our access rules (correctly) stopped them
> connecting. We have undone the filter change and the laptops have now
> updated.
>
> **What happens next:** we are reviewing why the filter change was not caught
> before it reached everyone, and we will share what we change. If your
> laptop has been switched off for a while, sign in as normal; it will update
> automatically within a few minutes.
>
> We are sorry for the lost morning, and thank you for your patience.
>
> Service Desk

### Español (sent to the Madrid distribution list, 09:24)

> **Asunto:** [Incidencia grave] Algunos portátiles no pueden abrir Outlook, Teams ni SharePoint
>
> **Qué ocurre:** desde las 10:00 (hora de Madrid) muchos portátiles Windows
> no pueden acceder a Microsoft 365 y muestran el mensaje "el dispositivo no
> cumple los requisitos de cumplimiento". El móvil sigue funcionando.
>
> **Qué puedes hacer ahora:** usa Outlook y Teams en el móvil. No reinicies
> varias veces ni reinstales nada; de momento no ayudará.
>
> **Qué estamos haciendo:** hemos localizado la configuración implicada y
> estamos aplicando la solución. No hace falta que llames para avisarnos; ya
> lo sabemos.
>
> **Próxima actualización:** antes de las 10:55 (hora de Madrid).

### Español (sent, 10:12 UK, update 3)

> **Asunto:** [Incidencia grave] Cómo volver a usar tu portátil
>
> Ya hemos aplicado una solución. Para volver a trabajar:
>
> 1. En el portátil, abre **Portal de empresa**, selecciona
>    **Configuración** y después **Sincronizar**. Espera 2 minutos.
> 2. Cierra y vuelve a abrir Outlook y Teams.
> 3. Si sigue sin funcionar, reinicia el portátil.
>
> Si después de reiniciar sigues sin acceso, responde a este correo o llama al
> servicio de soporte y te ayudaremos directamente. Próxima actualización
> antes de las 12:00 (hora de Madrid).

## Resolution

Root trigger: web-filter category change CHG-0391 blocked Defender signature
updates. Compliance policy requires up-to-date signatures, so after the grace
period devices became non-compliant and Conditional Access blocked them.
Workaround: temporary grace-period extension (emergency change). Fix: web
filter rolled back. Underlying causes and preventive actions are in the
problem record [TKT-007](TKT-007-problem-defender-updates-blocked.md).

## Major incident review (held Wed 25 Nov)

- **Went well:** declared within 18 minutes; updates on time; phones as an
  alternative channel; security involved before the workaround.
- **Went badly:** the desk took 41 contacts before the first all-staff
  message; nothing warned us during the ten days that 140 devices could not update.
- Actions are tracked in TKT-007.
