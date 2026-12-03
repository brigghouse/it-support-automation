# Intune policies as code (Windows)

Three Windows policies, stored in the JSON format that Microsoft Graph
returns when you export them, so they can be reviewed in pull requests and
tested in CI before anyone imports them.

| File | Graph type | What it enforces |
| --- | --- | --- |
| `compliance/windows-compliance-baseline.json` | `windows10CompliancePolicy` | BitLocker, Secure Boot, TPM, firewall, Defender and real-time protection on; signatures up to date; 12+ character password; supported Windows builds. Non-compliant devices are blocked by Conditional Access after a 72-hour grace period. |
| `configuration/windows-endpoint-protection.json` | `windows10EndpointProtectionConfiguration` | Silent BitLocker (XTS-AES 256, TPM), recovery key escrowed to Entra ID before encryption and rotated after use; Windows Firewall on for domain, private and public profiles; Defender tamper protection. |
| `configuration/windows-device-restrictions.json` | `windows10GeneralConfiguration` | Defender Antivirus (real-time, cloud protection, PUA blocking, signature checks every 4 hours) and the local sign-in password rules. |

`baseline-requirements.json` lists 32 settings the policies must contain,
each with a reason. `tests/Intune.Tests.ps1` runs
`Test-SOIntunePolicyBaseline` against them on every push, and also against
deliberately weakened copies in `tests/fixtures` to prove the check fails
when it should.

```powershell
Import-Module ./src/SupportOps/SupportOps.psd1
Test-SOIntunePolicyBaseline -PolicyPath ./intune -BaselinePath ./intune/baseline-requirements.json |
    Format-Table Id, Pass, Setting, Actual
```

## Importing into a test tenant

The files have no `id`, `createdDateTime` or assignments, so they can be
created with Microsoft Graph, for example:

```powershell
Connect-MgGraph -Scopes DeviceManagementConfiguration.ReadWrite.All
$body = Get-Content ./intune/configuration/windows-device-restrictions.json -Raw
Invoke-MgGraphRequest -Method POST -Uri 'https://graph.microsoft.com/v1.0/deviceManagement/deviceConfigurations' -Body $body
```

Compliance policies need a `scheduledActionsForRule` block (included) and
are created at `/deviceManagement/deviceCompliancePolicies`. Assign them to a
pilot group first.

## Limits

- These use the classic Intune templates (device restrictions and endpoint
  protection). New tenants often use the Settings Catalog and Endpoint
  security policies instead, which export in a different shape. The baseline
  checker works on any JSON property path, but the requirement file would
  need new paths.
- They have not been imported into a production tenant from this
  repository. The property names and values follow the Microsoft Graph v1.0
  schema for these types.
