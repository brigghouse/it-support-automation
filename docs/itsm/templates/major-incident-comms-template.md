# Major incident communication template

Used for every P1. The incident manager approves each message; the
communications role (usually the service desk) sends it. Write for a busy
non-technical reader on a phone.

## Rules

1. **First message within 15 minutes** of declaring the major incident, even if
   we do not know the cause yet. Silence makes people call the desk.
2. **Every message has the same four parts:** what is happening, what you can
   do now, what we are doing, when the next update is.
3. **Always give a next-update time and keep it**, even if the update is "no
   change yet".
4. **Plain words.** Say "you cannot open Outlook on your laptop", not
   "Conditional Access is failing CA03".
5. **No blame and no guesses** about the cause until it is confirmed.
6. **Same message, every channel:** email to all affected staff, status page,
   Teams announcement (people may only have their phone). Spanish version for
   the Madrid office, sent at the same time with times in Madrid time.
7. **Subject line prefix:** `[Major incident]` while open, `[Resolved]` at the
   end.

## Initial message

> **Subject:** [Major incident] {short description in user terms}
>
> **What is happening:** since around {time}, {who} cannot {what}. {What still
> works.}
>
> **What you can do now:** {workaround, or "please use X until we update you"}.
> You do not need to contact the service desk to report this; we know.
>
> **What we are doing:** our engineers are {investigating / working on a
> fix}. {Supplier involved, if relevant.}
>
> **Next update:** by {time}.

## Update message

> **Subject:** [Major incident] Update {n}: {short description}
>
> **Now:** {what has changed since the last update, in one or two
> sentences}.
>
> **What you can do:** {same or new instructions}.
>
> **Next update:** by {time}.

## Resolution message

> **Subject:** [Resolved] {short description}
>
> {Service} is working normally again for {who} since {time}.
>
> **What happened:** {one or two sentences, no jargon, no blame}.
>
> **If you still have a problem:** {for example "restart your laptop"; then
> "contact the service desk quoting {ticket}"}.
>
> **What happens next:** we are reviewing what happened and will share what
> we change {by when}.
>
> Thank you for your patience.

## Plantilla en español (mensaje inicial)

> **Asunto:** [Incidencia grave] {descripción breve}
>
> **Qué ocurre:** desde aproximadamente las {hora} (hora de Madrid), {quién}
> no puede {qué}. {Qué sigue funcionando.}
>
> **Qué puedes hacer ahora:** {solución temporal}. No hace falta que llames
> para avisarnos; ya lo sabemos.
>
> **Qué estamos haciendo:** nuestro equipo está {investigando / aplicando una
> solución}.
>
> **Próxima actualización:** antes de las {hora} (hora de Madrid).

## Internal message to IT and management (every 30 minutes)

| Field | Content |
| --- | --- |
| Incident / priority | {ticket}, P1, declared {time} |
| Impact | {users, sites, services, business processes} |
| Current status | {investigating / workaround in place / fix in progress / monitoring} |
| Actions since last update | {bullets} |
| Next actions and owners | {bullets} |
| Decisions needed | {for example: approve emergency change; contact supplier} |
| Next update | {time} |

A worked example of these messages is in
[TKT-006](../tickets/TKT-006-major-incident-device-compliance.md).
