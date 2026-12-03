BeforeAll {
    . (Join-Path $PSScriptRoot 'Stubs/ExternalCommands.ps1')
    Import-Module (Join-Path $PSScriptRoot '../src/SupportOps/SupportOps.psd1') -Force

    function Get-GroupRef([string] $Name) {
        [pscustomobject]@{
            Id                   = "id-$Name"
            AdditionalProperties = @{ '@odata.type' = '#microsoft.graph.group'; displayName = $Name }
        }
    }
    function Get-LicenceDetail([string] $Sku) {
        [pscustomobject]@{ SkuId = "sku-$Sku"; SkuPartNumber = $Sku }
    }
}

Describe 'Set-SOUserMove' {
    BeforeEach {
        $script:audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
        Mock -ModuleName SupportOps Get-MgSubscribedSku {
            @(
                [pscustomobject]@{ SkuId = 'sku-SPB'; SkuPartNumber = 'SPB'; ConsumedUnits = 200; PrepaidUnits = [pscustomobject]@{ Enabled = 300 } }
                [pscustomobject]@{ SkuId = 'sku-POWER_BI_PRO'; SkuPartNumber = 'POWER_BI_PRO'; ConsumedUnits = 5; PrepaidUnits = [pscustomobject]@{ Enabled = 25 } }
            )
        }
        Mock -ModuleName SupportOps Get-MgUser {
            [pscustomobject]@{ Id = 'user-id'; DisplayName = 'María López'; UserPrincipalName = 'maria.lopez@contoso.co.uk'; Department = 'Sales'; JobTitle = 'Sales Executive' }
        }
        Mock -ModuleName SupportOps Get-MgUserMemberOf {
            @(
                Get-GroupRef 'SG-AllStaff'; Get-GroupRef 'SG-MFA-Enforced'; Get-GroupRef 'SG-Intune-Windows-Users'
                Get-GroupRef 'SG-Sales'; Get-GroupRef 'SG-SharePoint-Sales'; Get-GroupRef 'SG-App-HubSpot'
                Get-GroupRef 'SG-Project-Apollo'
                # A directory role is returned by memberOf too and must be ignored.
                [pscustomobject]@{ Id = 'role-1'; AdditionalProperties = @{ '@odata.type' = '#microsoft.graph.directoryRole'; displayName = 'Reports Reader' } }
            )
        }
        Mock -ModuleName SupportOps Get-MgUserLicenseDetail { @(Get-LicenceDetail 'SPB') }
        Mock -ModuleName SupportOps Get-MgGroup {
            $name = $Filter -replace "^displayName eq '(.+)'$", '$1'
            [pscustomobject]@{ Id = "id-$name"; DisplayName = $name }
        }
        Mock -ModuleName SupportOps Update-MgUser { }
        Mock -ModuleName SupportOps New-MgGroupMember { }
        Mock -ModuleName SupportOps Remove-MgGroupMemberByRef { }
        Mock -ModuleName SupportOps Set-MgUserLicense { }
        Mock -ModuleName SupportOps Set-MgUserManagerByRef { }
    }

    It 'swaps Sales groups for Finance groups and adds the Finance licence' {
        $r = Set-SOUserMove -Identity 'maria.lopez@contoso.co.uk' -NewDepartment 'Finance' -NewJobTitle 'Accounts Assistant' `
            -TicketId 'SR-10457' -AuditLogPath $script:audit -Confirm:$false

        $r.Status | Should -Be 'Completed'
        $r.GroupsAdded | Should -Be @('SG-Finance', 'SG-SharePoint-Finance', 'SG-App-Sage')
        $r.GroupsRemoved | Should -Be @('SG-Sales', 'SG-SharePoint-Sales', 'SG-App-HubSpot')
        Should -Invoke -ModuleName SupportOps Update-MgUser -Times 1 -Exactly -ParameterFilter {
            $BodyParameter.department -eq 'Finance' -and $BodyParameter.jobTitle -eq 'Accounts Assistant'
        }
        Should -Invoke -ModuleName SupportOps Set-MgUserLicense -Times 1 -Exactly -ParameterFilter { $AddLicenses[0].SkuId -eq 'sku-POWER_BI_PRO' }
    }

    It 'never removes all-staff groups or groups that are not in the department map' {
        $null = Set-SOUserMove -Identity 'maria.lopez@contoso.co.uk' -NewDepartment 'Finance' -TicketId 'SR-1' -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Remove-MgGroupMemberByRef -Times 3 -Exactly
        Should -Invoke -ModuleName SupportOps Remove-MgGroupMemberByRef -Times 0 -Exactly -ParameterFilter { $GroupId -in 'id-SG-AllStaff', 'id-SG-Project-Apollo', 'role-1' }
    }

    It 'removes the department licence when moving out of Finance' {
        Mock -ModuleName SupportOps Get-MgUser { [pscustomobject]@{ Id = 'user-id'; DisplayName = 'Tom Reed'; Department = 'Finance' } }
        Mock -ModuleName SupportOps Get-MgUserLicenseDetail { @((Get-LicenceDetail 'SPB'), (Get-LicenceDetail 'POWER_BI_PRO')) }
        $null = Set-SOUserMove -Identity 'tom.reed@contoso.co.uk' -NewDepartment 'Sales' -TicketId 'SR-2' -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Set-MgUserLicense -Times 1 -Exactly -ParameterFilter { $RemoveLicenses -contains 'sku-POWER_BI_PRO' }
    }

    It 'keeps old access during a handover with -KeepPreviousAccess' {
        $r = Set-SOUserMove -Identity 'maria.lopez@contoso.co.uk' -NewDepartment 'Finance' -TicketId 'SR-3' -KeepPreviousAccess -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Remove-MgGroupMemberByRef -Times 0 -Exactly
        @($r.Steps | Where-Object Status -EQ 'Skipped').Count | Should -Be 3
        $r.GroupsRemoved | Should -BeNullOrEmpty
    }

    It 'changes nothing with -WhatIf' {
        $r = Set-SOUserMove -Identity 'maria.lopez@contoso.co.uk' -NewDepartment 'Finance' -TicketId 'SR-4' -AuditLogPath $script:audit -WhatIf
        Should -Invoke -ModuleName SupportOps Update-MgUser -Times 0 -Exactly
        Should -Invoke -ModuleName SupportOps New-MgGroupMember -Times 0 -Exactly
        Should -Invoke -ModuleName SupportOps Remove-MgGroupMemberByRef -Times 0 -Exactly
        Should -Invoke -ModuleName SupportOps Set-MgUserLicense -Times 0 -Exactly
        $r.Status | Should -Be 'WhatIf'
    }

    It 'throws for an unknown target department before changing anything' {
        { Set-SOUserMove -Identity 'maria.lopez@contoso.co.uk' -NewDepartment 'Legal' -TicketId 'SR-5' -AuditLogPath $script:audit -Confirm:$false } |
            Should -Throw "*Unknown department 'Legal'*"
        Should -Invoke -ModuleName SupportOps Update-MgUser -Times 0 -Exactly
    }
}

Describe 'Disable-SOUserLeaver' {
    BeforeEach {
        $script:audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
        $script:calls = [System.Collections.Generic.List[string]]::new()

        Mock -ModuleName SupportOps Get-MgUser {
            [pscustomobject]@{ Id = 'leaver-id'; DisplayName = 'Tom Reed'; UserPrincipalName = 'tom.reed@contoso.co.uk'; AccountEnabled = $true }
        }
        Mock -ModuleName SupportOps Get-MgUserMemberOf { @((Get-GroupRef 'SG-AllStaff'), (Get-GroupRef 'SG-Finance')) }
        Mock -ModuleName SupportOps Get-MgUserLicenseDetail { @((Get-LicenceDetail 'SPB'), (Get-LicenceDetail 'POWER_BI_PRO')) }
        Mock -ModuleName SupportOps Update-MgUser { $script:calls.Add('BlockSignIn') }
        Mock -ModuleName SupportOps Revoke-MgUserSignInSession { $script:calls.Add('Revoke'); $true }
        Mock -ModuleName SupportOps Set-Mailbox { $script:calls.Add($(if ($Type) { 'SharedMailbox' } else { 'HideFromGal' })) }
        Mock -ModuleName SupportOps Set-MailboxAutoReplyConfiguration { $script:calls.Add('OOO') }
        Mock -ModuleName SupportOps Add-MailboxPermission { $script:calls.Add('Delegate') }
        Mock -ModuleName SupportOps Remove-MgGroupMemberByRef { $script:calls.Add("RemoveGroup:$GroupId") }
        Mock -ModuleName SupportOps Set-MgUserLicense { $script:calls.Add('RemoveLicences') }
    }

    It 'runs the leaver steps in a safe order' {
        $r = Disable-SOUserLeaver -Identity 'tom.reed@contoso.co.uk' -TicketId 'SR-10501' -DelegateMailboxTo 'sarah.khan@contoso.co.uk' `
            -AuditLogPath $script:audit -Confirm:$false
        $r.Status | Should -Be 'Completed'
        $script:calls | Should -Be @('BlockSignIn', 'Revoke', 'SharedMailbox', 'HideFromGal', 'OOO', 'Delegate', 'RemoveGroup:id-SG-AllStaff', 'RemoveGroup:id-SG-Finance', 'RemoveLicences')
    }

    It 'blocks sign-in, converts to shared and removes every licence' {
        $null = Disable-SOUserLeaver -Identity 'tom.reed@contoso.co.uk' -TicketId 'SR-1' -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Update-MgUser -ParameterFilter { $BodyParameter.accountEnabled -eq $false -and $UserId -eq 'leaver-id' }
        Should -Invoke -ModuleName SupportOps Set-Mailbox -ParameterFilter { $Type -eq 'Shared' -and $Identity -eq 'tom.reed@contoso.co.uk' }
        Should -Invoke -ModuleName SupportOps Set-Mailbox -ParameterFilter { $HiddenFromAddressListsEnabled -eq $true }
        Should -Invoke -ModuleName SupportOps Set-MgUserLicense -ParameterFilter { ($RemoveLicenses -join ',') -eq 'sku-SPB,sku-POWER_BI_PRO' }
    }

    It 'sets an automatic reply that names the contact' {
        $null = Disable-SOUserLeaver -Identity 'tom.reed@contoso.co.uk' -TicketId 'SR-1' -DelegateMailboxTo 'sarah.khan@contoso.co.uk' -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Set-MailboxAutoReplyConfiguration -ParameterFilter {
            $AutoReplyState -eq 'Enabled' -and $ExternalAudience -eq 'All' -and $ExternalMessage -match 'Tom Reed no longer works' -and $ExternalMessage -match 'sarah.khan@contoso.co.uk'
        }
        Should -Invoke -ModuleName SupportOps Add-MailboxPermission -ParameterFilter { $User -eq 'sarah.khan@contoso.co.uk' -and $AccessRights -contains 'FullAccess' }
    }

    It 'keeps the licences if the mailbox could not be converted (protects mailbox data)' {
        Mock -ModuleName SupportOps Set-Mailbox { throw 'The operation could not be performed because object could not be found' } -ParameterFilter { $Type -eq 'Shared' }
        $r = Disable-SOUserLeaver -Identity 'tom.reed@contoso.co.uk' -TicketId 'SR-2' -AuditLogPath $script:audit -Confirm:$false -WarningAction SilentlyContinue
        Should -Invoke -ModuleName SupportOps Set-MgUserLicense -Times 0 -Exactly
        ($r.Steps | Where-Object Step -EQ 'Remove licences').Status | Should -Be 'Skipped'
        $r.Status | Should -Be 'Partial'
        # Sign-in is still blocked: the security steps do not depend on Exchange.
        Should -Invoke -ModuleName SupportOps Update-MgUser -Times 1 -Exactly
    }

    It 'leaves an audit trail including the access snapshot' {
        $null = Disable-SOUserLeaver -Identity 'tom.reed@contoso.co.uk' -TicketId 'SR-3' -AuditLogPath $script:audit -Confirm:$false
        $entries = @(Get-Content -LiteralPath $script:audit | ConvertFrom-Json)
        $snapshot = $entries | Where-Object action -EQ 'Snapshot access'
        $snapshot.detail.groups | Should -Be @('SG-AllStaff', 'SG-Finance')
        $snapshot.detail.licences | Should -Be @('SPB', 'POWER_BI_PRO')
        $entries.action | Should -Contain 'Block sign-in'
        $entries.action | Should -Contain 'Revoke sessions'
        $entries | ForEach-Object { $_.ticket | Should -Be 'SR-3' }
    }

    It 'writes the snapshot to a file for re-hire or rollback' {
        $dir = Join-Path $TestDrive 'leavers'
        $null = Disable-SOUserLeaver -Identity 'tom.reed@contoso.co.uk' -TicketId 'SR-4' -SnapshotPath $dir -AuditLogPath $script:audit -Confirm:$false
        $file = Join-Path $dir 'tom.reed_contoso.co.uk-SR-4.json'
        (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).Groups | Should -Contain 'SG-Finance'
    }

    It 'changes nothing with -WhatIf' {
        $r = Disable-SOUserLeaver -Identity 'tom.reed@contoso.co.uk' -TicketId 'SR-5' -SnapshotPath (Join-Path $TestDrive 'w') -AuditLogPath $script:audit -WhatIf
        $script:calls.Count | Should -Be 0
        $r.Status | Should -Be 'WhatIf'
        Test-Path -LiteralPath (Join-Path $TestDrive 'w') | Should -BeFalse
        Test-Path -LiteralPath $script:audit | Should -BeFalse
    }

    It 'is marked high impact so it prompts by default' {
        $meta = [System.Management.Automation.CommandMetadata]::new((Get-Command Disable-SOUserLeaver))
        $meta.ConfirmImpact | Should -Be 'High'
        $meta.SupportsShouldProcess | Should -BeTrue
    }
}
