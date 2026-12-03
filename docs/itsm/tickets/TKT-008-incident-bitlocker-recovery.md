# TKT-008 · Incident · Laptop asks for a BitLocker recovery key after an update

| Field | Value |
| --- | --- |
| Type | Incident |
| Opened | Thu 26 Nov 2026, 08:21 UK / 09:21 Madrid (phone) |
| Caller | Javier Romero, Warehouse Planner, Madrid office |
| Service / CI | Windows laptop MAD-LT-0123 (Intune managed, BitLocker) |
| Category | Hardware > Laptop > Encryption |
| Impact | Low: one user |
| Urgency | High: cannot start the laptop; planning file due at noon |
| Priority | **P3** (Low × High) |
| SLA | Response 4 business hours: met (1 min). Resolution 3 business days: met (24 min) |
| Assigned | Service Desk L1 |
| Resolution code | Resolved: recovery key provided after identity check; key rotated |
| Knowledge | [KB-005 Your laptop asks for a BitLocker recovery key](../kb/KB-005-bitlocker-recovery.md) |

## Description (as reported)

> "Al encender el portátil sale una pantalla azul que pide la clave de
> recuperación de BitLocker. Ayer por la noche se instaló una actualización."

## Work notes (internal)

| Time (UK) | Note |
| --- | --- |
| 08:21 | Call in Spanish. Recovery screen shows Key ID starting `4F2A1C`. |
| 08:23 | **Identity check:** the recovery key unlocks all data on the disk, so it is only given to the verified device owner. Called back on his mobile from the HR system; asked for his employee ID; confirmed the device MAD-LT-0123 is assigned to him in Intune. Recorded as `CallbackToRegisteredNumber`. |
| 08:25 | Intune > Devices > MAD-LT-0123 > Recovery keys: key with matching ID `4F2A1C…` present (escrowed to Entra ID as required by the BitLocker policy, setting BL-04 in `intune/baseline-requirements.json`). Viewing the key is logged in the Entra audit log. |
| 08:27 | Read the 48-digit key in groups of six, he typed it; Windows started. |
| 08:30 | Cause: Intune shows a firmware (BIOS) update applied by the vendor tool last night. A firmware update changes the TPM measurements, so BitLocker asks for the key once. The vendor tool should suspend BitLocker first; this one did not. |
| 08:36 | Ran `Get-SODeviceHealth` remotely: BitLocker C: "On / FullyEncrypted", Pass. No other issues. |
| 08:40 | **Rotated the recovery key** from Intune (Devices > MAD-LT-0123 > BitLocker key rotation) because the old one was read out on a call. The policy has rotation enabled (`bitLockerRecoveryPasswordRotation`, BL-06), and the new key appeared in Intune at 08:44. |
| 08:45 | Resolved; user confirmed. Closed 27 Nov. |
| 08:50 | Checked Intune for other devices updated by the same firmware package last night: 6. One more had already called (TKT linked). Told L2 so they can pause the package. |

## Customer communication

### Español (sent)

> **Asunto:** [TKT-008] Tu portátil ya arranca: qué ha pasado con BitLocker
>
> Hola Javier:
>
> Tu portátil ya funciona con normalidad. Te explicamos qué ocurrió:
>
> - Anoche se instaló una actualización del firmware (BIOS) del portátil.
>   Por seguridad, BitLocker pide la clave de recuperación una vez cuando
>   cambia el firmware. Tus archivos no corrieron ningún riesgo.
> - Como la clave se leyó por teléfono, la hemos cambiado por una nueva. No
>   tienes que hacer nada; la nueva clave está guardada de forma segura.
>
> Si vuelve a aparecer esta pantalla, llámanos al +44 20 7946 0000 desde tu
> móvil. Nunca compartas la clave por correo ni por chat, y nadie del servicio
> de soporte te la pedirá.
>
> Tienes más información en el artículo KB-005.
>
> Un saludo,
> Service Desk

### English

> **Subject:** [TKT-008] Your laptop starts again: what happened with BitLocker
>
> Hi Javier,
>
> Your laptop is working normally again. Here is what happened:
>
> - Last night a firmware (BIOS) update was installed on the laptop. For
>   security, BitLocker asks for the recovery key once when the firmware
>   changes. Your files were never at risk.
> - Because the key was read out over the phone, we have replaced it with a
>   new one. You do not need to do anything; the new key is stored securely.
>
> If you see this screen again, call us on +44 20 7946 0000 from your mobile.
> Never share the key by email or chat; nobody from the service desk will ask
> you for it.
>
> There is more in KB-005.
>
> Kind regards,
> Service Desk

## Resolution

Firmware update without BitLocker suspension triggered recovery. Key
provided after a call-back identity check, then rotated. Firmware package
paused by L2 (their task), and the vendor tool configuration corrected to
suspend BitLocker for one reboot.
