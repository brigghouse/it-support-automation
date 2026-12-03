# TKT-001 · Incident · Cannot approve sign-in after changing phone

| Field | Value |
| --- | --- |
| Type | Incident |
| Opened | Mon 16 Nov 2026, 09:12 UK (phone call) |
| Caller | Lucía Ortega, Operations Manager, Madrid office |
| Service / CI | Microsoft 365 sign-in (Entra ID MFA) |
| Category | Access > Multi-factor authentication |
| Impact | Low: one user |
| Urgency | High: cannot open email or Teams, no workaround |
| Priority | **P3** (Low × High) |
| SLA | Response 4 business hours: met (2 min). Resolution 3 business days: met (38 min) |
| Assigned | Service Desk L1 |
| Resolution code | Resolved: MFA method re-registered |
| Knowledge | [KB-001 Set up the Authenticator app on a new phone](../kb/KB-001-mfa-new-phone.md) |

## Description (as reported)

> "I got a new phone over the weekend. Now when I log in, it asks me to approve
> on the Authenticator app, but the app on my new phone has no account in it.
> My old phone was traded in at the shop."

## Work notes (internal)

| Time (UK) | Note |
| --- | --- |
| 09:12 | Call taken. User speaks Spanish; conversation in Spanish. Single user, fully blocked from M365. P3 per matrix. |
| 09:14 | **Identity check before any change to sign-in methods.** Caller ID not trusted on its own. Called back on the mobile number in the HR system (not the number she called from, which was the new phone): matched. Confirmed employee ID and manager name. Recorded as `CallbackToRegisteredNumber`. |
| 09:17 | Entra admin centre > Users > Lucía Ortega > Authentication methods: one method, Microsoft Authenticator on "iPhone 12". No phone/SMS method. Sign-in logs: 6 failures since 08:51, error 500121 (strong authentication request not completed). No sign-ins from unknown locations or countries, so this looks like a lost method, not an attack. |
| 09:20 | Old device traded in, so the old registration cannot be used and should be removed anyway. Deleted the old Authenticator registration. Issued a Temporary Access Pass (one use, 60 minutes) and read it to her on the call-back number. |
| 09:31 | Guided her through KB-001 on the call. Authenticator added; test sign-in on Outlook and Teams successful. Suggested adding a second method (phone call to her mobile) so a lost phone does not lock her out next time; she agreed and added it during the call. |
| 09:40 | Revoked old sessions (Revoke-MgUserSignInSession) as the old phone had been handed over to a shop. Confirmed the user can sign in again afterwards. |
| 09:50 | Resolved, waiting for customer confirmation. |
| 11:05 | Customer replied "todo funciona, gracias". Closed. |

## Customer communication

The message actually sent is marked **(sent)**. The desk writes both languages
from the same template so Madrid and London users get the same information.

### Español (sent)

> **Asunto:** [TKT-001] Acceso restablecido: Authenticator en tu nuevo móvil
>
> Hola Lucía:
>
> Gracias por llamarnos tan pronto. Ya hemos eliminado el registro de tu
> móvil anterior y has configurado Microsoft Authenticator en el nuevo; lo
> comprobamos juntas en Outlook y Teams durante la llamada.
>
> También añadimos una llamada a tu móvil como segundo método. Así, si
> vuelves a cambiar de teléfono, podrás entrar sin esperar al servicio de
> soporte.
>
> Por seguridad, hemos cerrado las sesiones abiertas en el móvil antiguo.
> Puede que Outlook o Teams te pidan iniciar sesión una vez más hoy; es normal.
>
> Para la próxima vez, aquí tienes los pasos:
> KB-001 "Configurar Authenticator en un móvil nuevo".
>
> Si todo sigue funcionando, no hace falta que respondas; cerraremos la
> incidencia en dos días laborables.
>
> Un saludo,
> Service Desk · +44 20 7946 0000 · `servicedesk@contoso.co.uk`

### English

> **Subject:** [TKT-001] Access restored: Authenticator on your new phone
>
> Hi Lucía,
>
> Thanks for calling us straight away. We have removed your old phone's
> registration and you have set up Microsoft Authenticator on the new one; we
> checked Outlook and Teams together on the call.
>
> We also added a phone call to your mobile as a second method, so if you
> change phones again you can still sign in without waiting for the desk.
>
> For security we signed out the sessions on the old phone. Outlook or Teams
> may ask you to sign in once more today; that is expected.
>
> For next time, the steps are in KB-001 "Set up the Authenticator app on a
> new phone".
>
> If everything keeps working there is no need to reply; we will close the
> ticket in two working days.
>
> Kind regards,
> Service Desk

## Resolution

Old Authenticator registration removed; Temporary Access Pass issued after a
call-back identity check; user registered Authenticator on the new phone and a
backup phone-call method; old sessions revoked.

## Follow-up

- Trend: third "new phone" MFA ticket this month. Raised with the L2 identity
  lead: ask Communications to remind staff to move Authenticator *before*
  trading in a phone (link to KB-001), and review whether a second method
  should be mandatory at registration.
