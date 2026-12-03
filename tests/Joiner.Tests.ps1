BeforeAll {
    . (Join-Path $PSScriptRoot 'Stubs/ExternalCommands.ps1')
    Import-Module (Join-Path $PSScriptRoot '../src/SupportOps/SupportOps.psd1') -Force

    function Get-StarterRow {
        param(
            [string] $GivenName = 'Priya',
            [string] $Surname = 'Shah',
            [string] $Department = 'Finance',
            [string] $JobTitle = 'Accounts Assistant',
            [string] $UsageLocation = 'GB',
            [string] $ManagerUpn = 'sarah.khan@contoso.co.uk'
        )
        [pscustomobject]@{
            GivenName = $GivenName; Surname = $Surname; Department = $Department; JobTitle = $JobTitle
            UsageLocation = $UsageLocation; ManagerUpn = $ManagerUpn; EmployeeId = 'E1042'; StartDate = '2026-12-07'
        }
    }
}

Describe 'New-SOUser' {
    BeforeEach {
        $script:audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
        $script:sentPasswords = [System.Collections.Generic.List[string]]::new()
        $script:spbConsumed = 280

        Mock -ModuleName SupportOps Get-MgSubscribedSku {
            @(
                [pscustomobject]@{ SkuId = 'sku-spb'; SkuPartNumber = 'SPB'; ConsumedUnits = $script:spbConsumed; PrepaidUnits = [pscustomobject]@{ Enabled = 300 } }
                [pscustomobject]@{ SkuId = 'sku-pbi'; SkuPartNumber = 'POWER_BI_PRO'; ConsumedUnits = 10; PrepaidUnits = [pscustomobject]@{ Enabled = 25 } }
            )
        }
        Mock -ModuleName SupportOps Get-MgGroup {
            $name = $Filter -replace "^displayName eq '(.+)'$", '$1'
            [pscustomobject]@{ Id = "id-$name"; DisplayName = $name }
        }
        # No UPN collision; manager lookup returns an object.
        Mock -ModuleName SupportOps Get-MgUser { $null } -ParameterFilter { $Filter }
        Mock -ModuleName SupportOps Get-MgUser { [pscustomobject]@{ Id = 'manager-id' } } -ParameterFilter { $UserId }
        Mock -ModuleName SupportOps New-MgUser {
            $script:sentPasswords.Add($BodyParameter.passwordProfile.password)
            [pscustomobject]@{ Id = 'new-user-id'; UserPrincipalName = $BodyParameter.userPrincipalName }
        }
        Mock -ModuleName SupportOps New-MgGroupMember { }
        Mock -ModuleName SupportOps Set-MgUserLicense { }
        Mock -ModuleName SupportOps Set-MgUserManagerByRef { }
        Mock -ModuleName SupportOps Set-Secret { }
    }

    Context 'normal joiner' {
        BeforeEach {
            $script:result = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-10422' -AuditLogPath $script:audit -Confirm:$false
        }

        It 'creates the account with a forced password change and the HR attributes' {
            Should -Invoke -ModuleName SupportOps New-MgUser -Times 1 -Exactly -ParameterFilter {
                $BodyParameter.userPrincipalName -eq 'priya.shah@contoso.co.uk' -and
                $BodyParameter.department -eq 'Finance' -and
                $BodyParameter.usageLocation -eq 'GB' -and
                $BodyParameter.employeeId -eq 'E1042' -and
                $BodyParameter.passwordProfile.forceChangePasswordNextSignIn -eq $true
            }
            $script:result.Status | Should -Be 'Completed'
            $script:result.UserPrincipalName | Should -Be 'priya.shah@contoso.co.uk'
        }

        It 'adds the all-staff groups and the department groups' {
            Should -Invoke -ModuleName SupportOps New-MgGroupMember -Times 6 -Exactly
            Should -Invoke -ModuleName SupportOps New-MgGroupMember -ParameterFilter { $GroupId -eq 'id-SG-App-Sage' -and $DirectoryObjectId -eq 'new-user-id' }
            Should -Invoke -ModuleName SupportOps New-MgGroupMember -ParameterFilter { $GroupId -eq 'id-SG-MFA-Enforced' }
        }

        It 'assigns the base licence and the department licence' {
            Should -Invoke -ModuleName SupportOps Set-MgUserLicense -Times 2 -Exactly
            Should -Invoke -ModuleName SupportOps Set-MgUserLicense -ParameterFilter { $AddLicenses[0].SkuId -eq 'sku-pbi' }
        }

        It 'sets the manager by reference' {
            Should -Invoke -ModuleName SupportOps Set-MgUserManagerByRef -Times 1 -Exactly -ParameterFilter {
                $BodyParameter.'@odata.id' -eq 'https://graph.microsoft.com/v1.0/users/manager-id'
            }
        }

        It 'returns the temporary password only as a SecureString' {
            $script:result.TemporaryPassword | Should -BeOfType [securestring]
            $script:result.CredentialDelivery | Should -Be 'ReturnedAsSecureString'
            ($script:result.TemporaryPassword | ConvertFrom-SecureString -AsPlainText) | Should -Be $script:sentPasswords[0]
        }

        It 'never writes the password to the audit trail' {
            $log = Get-Content -LiteralPath $script:audit -Raw
            $script:sentPasswords[0] | Should -Not -BeNullOrEmpty
            $log | Should -Not -Match ([regex]::Escape($script:sentPasswords[0]))
            $log | Should -Not -Match '(?i)"password"'
        }

        It 'writes an audit entry per change, each tagged with the ticket' {
            $entries = Get-Content -LiteralPath $script:audit | ConvertFrom-Json
            $entries.Count | Should -BeGreaterOrEqual 10
            $entries | ForEach-Object { $_.ticket | Should -Be 'SR-10422' }
            $entries.action | Should -Contain 'Create user'
        }
    }

    It 'never prints the password on any output stream' {
        $all = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-1' -AuditLogPath $script:audit -Confirm:$false -Verbose *>&1 | Out-String
        $script:sentPasswords[0] | Should -Not -BeNullOrEmpty
        $all | Should -Not -Match ([regex]::Escape($script:sentPasswords[0]))
    }

    It 'stores the password in a SecretManagement vault when -VaultName is given' {
        $r = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-2' -VaultName 'HelpdeskVault' -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Set-Secret -Times 1 -Exactly -ParameterFilter {
            $Vault -eq 'HelpdeskVault' -and $Name -eq 'TempCredential-priya.shah@contoso.co.uk' -and $Secret -is [securestring]
        }
        $r.TemporaryPassword | Should -BeNullOrEmpty
        $r.CredentialDelivery | Should -Be 'SecretVault:HelpdeskVault/TempCredential-priya.shah@contoso.co.uk'
    }

    It 'removes accents and spaces when building the UPN' {
        $r = Get-StarterRow -GivenName 'José' -Surname 'Núñez García' -UsageLocation 'ES' |
            New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-3' -AuditLogPath $script:audit -Confirm:$false
        $r.UserPrincipalName | Should -Be 'jose.nunezgarcia@contoso.co.uk'
        Should -Invoke -ModuleName SupportOps New-MgUser -ParameterFilter { $BodyParameter.displayName -eq 'José Núñez García' -and $BodyParameter.usageLocation -eq 'ES' }
    }

    It 'adds a number when the UPN is already taken' {
        Mock -ModuleName SupportOps Get-MgUser { [pscustomobject]@{ Id = 'existing' } } -ParameterFilter { $Filter -eq "userPrincipalName eq 'priya.shah@contoso.co.uk'" }
        Mock -ModuleName SupportOps Get-MgUser { $null } -ParameterFilter { $Filter -and $Filter -ne "userPrincipalName eq 'priya.shah@contoso.co.uk'" }
        $r = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-4' -AuditLogPath $script:audit -Confirm:$false
        $r.UserPrincipalName | Should -Be 'priya.shah2@contoso.co.uk'
    }

    Context '-WhatIf' {
        It 'plans every step but changes nothing and writes no audit entries' {
            $r = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-5' -AuditLogPath $script:audit -WhatIf
            Should -Invoke -ModuleName SupportOps New-MgUser -Times 0 -Exactly
            Should -Invoke -ModuleName SupportOps New-MgGroupMember -Times 0 -Exactly
            Should -Invoke -ModuleName SupportOps Set-MgUserLicense -Times 0 -Exactly
            Should -Invoke -ModuleName SupportOps Set-Secret -Times 0 -Exactly
            $r.Status | Should -Be 'WhatIf'
            @($r.Steps | Where-Object Step -EQ 'Add to group').Count | Should -Be 6
            Test-Path -LiteralPath $script:audit | Should -BeFalse
        }

        It 'still validates the groups against the tenant (read-only)' {
            $null = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-5' -AuditLogPath $script:audit -WhatIf
            Should -Invoke -ModuleName SupportOps Get-MgGroup -Times 6 -Exactly
        }
    }

    Context 'bad input and tenant problems' {
        It 'rejects a row without UsageLocation (licences cannot be assigned without it)' {
            $r = Get-StarterRow -UsageLocation '' | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-6' -AuditLogPath $script:audit -Confirm:$false
            $r.Status | Should -Be 'Failed'
            $r.Steps[0].Detail | Should -Match 'missing UsageLocation'
            Should -Invoke -ModuleName SupportOps New-MgUser -Times 0 -Exactly
        }

        It 'rejects an unknown department and lists the valid ones' {
            $r = Get-StarterRow -Department 'Marketing' | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-7' -AuditLogPath $script:audit -Confirm:$false
            $r.Status | Should -Be 'Failed'
            $r.Steps[0].Detail | Should -Match "Unknown department 'Marketing'.*Finance"
        }

        It 'stops before creating the user when a mapped group does not exist' {
            Mock -ModuleName SupportOps Get-MgGroup { } -ParameterFilter { $Filter -match 'SG-App-Sage' }
            $r = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-8' -AuditLogPath $script:audit -Confirm:$false
            $r.Status | Should -Be 'Failed'
            ($r.Steps | Where-Object Status -EQ 'Failed').Detail | Should -Match 'SG-App-Sage'
            Should -Invoke -ModuleName SupportOps New-MgUser -Times 0 -Exactly
        }

        It 'creates the user but reports Partial when no licence is free' {
            $script:spbConsumed = 300
            $r = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-9' -AuditLogPath $script:audit -Confirm:$false
            $r.Status | Should -Be 'Partial'
            ($r.Steps | Where-Object { $_.Target -eq 'SPB' }).Detail | Should -Match 'No free licences \(300/300 used\)'
            Should -Invoke -ModuleName SupportOps Set-MgUserLicense -Times 1 -Exactly
        }

        It 'does not over-commit the last free licence across a batch' {
            $script:spbConsumed = 299
            $rows = @((Get-StarterRow), (Get-StarterRow -GivenName 'Tom' -Surname 'Reed'))
            $results = $rows | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-10' -AuditLogPath $script:audit -Confirm:$false
            $results[0].Status | Should -Be 'Completed'
            $results[1].Status | Should -Be 'Partial'
        }

        It 'records a Graph failure on the step instead of throwing' {
            Mock -ModuleName SupportOps New-MgGroupMember { throw 'Request_ResourceNotFound' } -ParameterFilter { $GroupId -eq 'id-SG-App-Sage' }
            $r = Get-StarterRow | New-SOUser -Domain 'contoso.co.uk' -TicketId 'SR-11' -AuditLogPath $script:audit -Confirm:$false -WarningAction SilentlyContinue
            $r.Status | Should -Be 'Partial'
            ($r.Steps | Where-Object Status -EQ 'Failed').Target | Should -Be 'SG-App-Sage'
            (Get-Content $script:audit | ConvertFrom-Json | Where-Object result -EQ 'Failed').target | Should -Be 'SG-App-Sage'
        }
    }
}
