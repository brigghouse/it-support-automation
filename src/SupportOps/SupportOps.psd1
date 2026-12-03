@{
    RootModule           = 'SupportOps.psm1'
    ModuleVersion        = '0.3.0'
    GUID                 = '6f1d3c2e-7a4b-4f0e-9c1d-2b8e5a7f4c31'
    Author               = 'Ian Brighouse'
    Copyright            = '(c) 2026 Ian Brighouse. MIT licence.'
    Description          = 'Service desk automation: joiner/mover/leaver for Microsoft 365, on-prem AD helpers, endpoint triage and network troubleshooting.'
    PowerShellVersion    = '7.2'
    CompatiblePSEditions = @('Core')

    # Microsoft.Graph, ExchangeOnlineManagement, ActiveDirectory and
    # Microsoft.PowerShell.SecretManagement are deliberately NOT listed as
    # RequiredModules. Each function checks for the cmdlets it needs at run time
    # (Assert-SOCommand), so the triage and network functions work on a laptop
    # that has none of them installed, and the tests run without a tenant.

    FunctionsToExport    = @(
        'New-SOUser'
        'Set-SOUserMove'
        'Disable-SOUserLeaver'
        'Unlock-SOADAccount'
        'Reset-SOADPassword'
        'Get-SOStaleADObject'
        'Get-SODeviceHealth'
        'ConvertTo-SODeviceHealth'
        'Export-SODeviceHealthReport'
        'Test-SOConnectivity'
        'Test-SOIntunePolicyBaseline'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()

    PrivateData          = @{
        PSData = @{
            Tags         = @('ServiceDesk', 'MicrosoftGraph', 'Entra', 'ActiveDirectory', 'Intune', 'Troubleshooting')
            LicenseUri   = 'https://opensource.org/licenses/MIT'
            ReleaseNotes = 'Portfolio release; see README.md'
        }
    }
}
