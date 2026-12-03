# TKT-010 · Incident (security) · User entered their password on a phishing page

| Field | Value |
| --- | --- |
| Type | Incident, security category |
| Opened | Wed 2 Dec 2026, 11:48 UK (user used the Report button, then phoned) |
| Caller | Amira Haddad, Customer Service Advisor, London |
| Service / CI | Microsoft 365 account `amira.haddad@contoso.co.uk` |
| Category | Security > Phishing > Credentials entered |
| Impact | High: possible account compromise (security incidents are never below P2) |
| Urgency | Medium: reported within 10 minutes; no sign of misuse yet |
| Priority | **P2** (High × Medium) |
| SLA | Response 30 min: met (2 min). Containment within 30 min: met (14 min). Resolution 8 business hours: met (3 h 10 min) |
| Assigned | Service Desk L1 (containment) → Security on-call (investigation), functional escalation at 11:55 |
| Resolution code | Resolved: account secured, no evidence of misuse |
| Knowledge | [KB-008 How to report a suspicious email](../kb/KB-008-report-phishing.md) |

## Description (as reported)

> "I got an email saying a shared document was waiting, from a supplier we
> use. I clicked it and typed my password, then it went to a blank page. I
> think it was fake. I pressed Report straight away."

## Work notes (internal)

| Time (UK) | Note |
| --- | --- |
| 11:48 | Report received via the Report button (KB-008) and a phone call. Thanked her for reporting quickly. |
| 11:50 | Identity confirmed (she is calling from her desk phone, extension matches the directory, and she is on site). |
| 11:52 | **Containment (desk runbook, before investigating):** reset password (forced change at next sign-in, new password set by her on the call); `Revoke-MgUserSignInSession`; checked authentication methods: only her own Authenticator, registered in 2024. No new methods. |
| 11:55 | Escalated to security on-call with the message ID and the link. Security took over the email investigation; the desk kept the user contact. |
| 12:02 | Entra sign-in logs (last 24 h): one **failed** sign-in at 11:43 from an IP in a country where we have no staff, with the correct password but MFA not completed ("MFA denied: user declined"). She confirms she got an unexpected approval request and declined it. So the attacker had the password but did not get in. |
| 12:05 | Mailbox checks: no new inbox rules, no forwarding, no new app consents. |
| 12:20 | Security: same email delivered to 23 mailboxes. Soft-deleted from all with a purge in Defender for Office 365; sender domain and URL blocked. Three other users clicked; none entered details (confirmed by security with each). |
| 12:40 | Security added the sign-in IP to the "blocked locations" named location. |
| 14:58 | Security closed their investigation: credentials phished, sign-in blocked by MFA, no data accessed. Recommended number-matching reminder for all staff (already enforced; awareness only). |
| 15:00 | Resolved. Customer told; closed next day. |

## Customer communication

### English (sent)

> **Subject:** [TKT-010] Your account is secure: thank you for reporting so fast
>
> Hi Amira,
>
> Thank you for reporting that email straight away and for calling us. That
> speed made the difference.
>
> Here is what we found and did:
>
> - The email was a phishing attempt. Someone did try to sign in with your
>   password, but they were stopped because you declined the Authenticator
>   request. They did not get into your account.
> - You have set a new password, and we signed out every session on your
>   account, so the old password is now useless.
> - We removed the same email from everyone else's mailbox and blocked the
>   sender.
>
> Nothing else is needed from you. If you ever get an Authenticator request
> you did not start, decline it and call us, as you did today.
>
> No one will be disciplined for clicking a phishing link: reporting quickly
> is exactly what we ask for. KB-008 has the steps if you need them again.
>
> Kind regards,
> Service Desk

### Español

> **Asunto:** [TKT-010] Tu cuenta está protegida: gracias por avisar tan rápido
>
> Hola Amira:
>
> Gracias por informar de ese correo enseguida y por llamarnos. Esa rapidez
> marcó la diferencia.
>
> Esto es lo que encontramos y lo que hicimos:
>
> - El correo era un intento de phishing. Alguien intentó iniciar sesión con
>   tu contraseña, pero no pudo porque rechazaste la solicitud de
>   Authenticator. No accedió a tu cuenta.
> - Has puesto una contraseña nueva y cerramos todas las sesiones de tu
>   cuenta, así que la contraseña anterior ya no sirve.
> - Eliminamos el mismo correo de los buzones de todos y bloqueamos al
>   remitente.
>
> No tienes que hacer nada más. Si alguna vez recibes una solicitud de
> Authenticator que no has iniciado tú, recházala y llámanos, como hiciste hoy.
>
> Nadie va a recibir una sanción por hacer clic en un enlace de phishing:
> avisar rápido es justo lo que pedimos. El artículo KB-008 tiene los pasos.
>
> Un saludo,
> Service Desk

## Resolution

Credentials phished; attacker sign-in blocked by MFA. Contained by the desk in
14 minutes (password reset, sessions revoked, methods and mailbox rules
checked); email purged tenant-wide and investigation completed by security.
