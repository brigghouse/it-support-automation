# TKT-002 · Incident · VPN will not connect from a hotel

| Field | Value |
| --- | --- |
| Type | Incident |
| Opened | Tue 17 Nov 2026, 19:40 UK (self-service portal, from a colleague's phone) |
| Caller | Daniel Osei, Key Account Manager, travelling (Manchester) |
| Service / CI | Remote access VPN (Always On VPN) / laptop LDN-LT-0388 |
| Category | Network > Remote access |
| Impact | Low: one user |
| Urgency | Medium: needs the CRM for a 09:00 client meeting; can use webmail tonight |
| Priority | **P4** (Low × Medium) |
| SLA | Response 1 business day: met (next morning 08:04). Resolution 10 business days: met (08:31) |
| Assigned | Service Desk L1 |
| Resolution code | Resolved: environment (captive portal); no fault in VPN |
| Knowledge | [KB-002 VPN will not connect](../kb/KB-002-vpn-not-connecting.md) |

## Description (as reported)

> "VPN says 'Connecting' then 'The remote connection was not made because the
> attempted VPN tunnels failed'. Internet seems to work on my phone. Hotel
> Wi-Fi. Need the CRM first thing tomorrow."

## Work notes (internal)

| Time (UK) | Note |
| --- | --- |
| 19:40 | Logged out of hours. Auto-acknowledgement only; not counted as response. |
| 08:04 | Called Daniel. Still at the hotel. Webmail works on his phone (mobile data). P4 kept: the meeting is at 09:00 but CRM is also available in the browser through the published app, which he did not know about. Gave him the link as an immediate workaround. |
| 08:09 | Asked him to open a browser on the laptop: hotel login page appeared, so the laptop was behind the **captive portal** (Wi-Fi connected, but no internet until he accepts the terms). Windows had shown "No internet" which he had not noticed. |
| 08:12 | Ran `Test-SOConnectivity -Target vpn.contoso.co.uk,login.microsoftonline.com -Port 443` over Quick Assist *before* he accepted the portal page, to record the evidence: gateway answers, DNS resolves, TCP 443 fails on both targets, no proxy. Diagnosis line: "DNS works but no TCP connection succeeds and no proxy is set: outbound traffic is blocked (firewall, captive portal on hotel/guest Wi-Fi)". Output attached. |
| 08:15 | He accepted the hotel terms. Re-ran the test: all Pass. VPN connected first time. |
| 08:20 | Checked for anything else: laptop health report (Get-SODeviceHealth) Pass except uptime 16 days. Asked him to restart tonight to install the pending update. |
| 08:31 | Resolved on the call; customer confirmed. Closed. |

## Customer communication

### English (sent)

> **Subject:** [TKT-002] VPN working again: hotel Wi-Fi login page
>
> Hi Daniel,
>
> Thanks for your patience last night. The VPN itself was fine: the hotel
> Wi-Fi was waiting for you to accept its terms on a login page, and until
> then it blocks everything except that page. Windows does not always pop the
> page up, which is why it was easy to miss.
>
> Next time, if the VPN will not connect on hotel, train or café Wi-Fi:
>
> 1. Open a browser and try any website. If a login or terms page appears,
>    complete it.
> 2. Then connect the VPN again.
>
> KB-002 "VPN will not connect" has these and a few more checks.
>
> Also, for out-of-hours problems that stop you working, please call the
> on-call number on the back of your ID card rather than using the portal; the
> portal is only read during business hours.
>
> Good luck with the meeting.
>
> Kind regards,
> Service Desk

### Español

> **Asunto:** [TKT-002] La VPN vuelve a funcionar: página de acceso del Wi-Fi del hotel
>
> Hola Daniel:
>
> Gracias por tu paciencia anoche. La VPN no tenía ningún fallo: el Wi-Fi del
> hotel esperaba a que aceptaras sus condiciones en una página de acceso y,
> hasta entonces, bloquea todo lo demás. Windows no siempre muestra esa página,
> por eso era fácil no verla.
>
> La próxima vez, si la VPN no conecta en el Wi-Fi de un hotel, tren o
> cafetería:
>
> 1. Abre el navegador y entra en cualquier web. Si aparece una página de
>    acceso o de condiciones, complétala.
> 2. Después vuelve a conectar la VPN.
>
> En el artículo KB-002 tienes estos pasos y algunas comprobaciones más.
>
> Para problemas fuera de horario que te impidan trabajar, llama al número de
> guardia que aparece en tu tarjeta; el portal solo se revisa en horario
> laboral.
>
> Un saludo,
> Service Desk

## Resolution

No fault. Captive portal on hotel Wi-Fi blocked outbound traffic. User
completed the portal; VPN connected. Workaround (browser access to CRM)
documented for next time.

## Follow-up

- Suggested to L2: the VPN client's error text does not mention captive
  portals. Add a line to the VPN tile in the Company Portal app pointing to
  KB-002. Logged as improvement IMP-014.
