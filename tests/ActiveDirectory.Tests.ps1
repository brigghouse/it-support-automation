BeforeAll {
    . (Join-Path $PSScriptRoot 'Stubs/ExternalCommands.ps1')
    Import-Module (Join-Path $PSScriptRoot '../src/SupportOps/SupportOps.psd1') -Force

    $fixture = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/ad-objects.json') -Raw | ConvertFrom-Json
    function ConvertTo-FakeAdObject($Item) {
        $o = [ordered]@{
            Name               = $Item.Name
            SamAccountName     = $Item.SamAccountName
            DistinguishedName  = $Item.DistinguishedName
            whenCreated        = [datetime]$Item.whenCreated
            lastLogonTimestamp = if ($Item.lastLogonUtc) { ([datetime]$Item.lastLogonUtc).ToUniversalTime().ToFileTimeUtc() } else { $null }
            Enabled            = $true
        }
        if ($Item.PSObject.Properties['OperatingSystem']) { $o.OperatingSystem = $Item.OperatingSystem }
        [pscustomobject]$o
    }
    $script:fakeUsers = @($fixture.users | ForEach-Object { ConvertTo-FakeAdObject $_ })
    $script:fakeComputers = @($fixture.computers | ForEach-Object { ConvertTo-FakeAdObject $_ })
    $script:asOf = [datetime]::Parse('2026-11-20T09:00:00Z').ToUniversalTime()
}

Describe 'Unlock-SOADAccount' {
    BeforeEach {
        $script:audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
        Mock -ModuleName SupportOps Unlock-ADAccount { }
    }

    It 'unlocks a locked account and reports the last bad attempt' {
        Mock -ModuleName SupportOps Get-ADUser {
            [pscustomobject]@{ SamAccountName = 'jsmith'; LockedOut = $true; BadLogonCount = 5; LastBadPasswordAttempt = [datetime]'2026-11-20T08:12:00'; Enabled = $true; PasswordExpired = $false }
        }
        $r = Unlock-SOADAccount -Identity 'jsmith' -TicketId 'INC-20311' -Server 'dc01.contoso.local' -AuditLogPath $script:audit -Confirm:$false
        $r.Status | Should -Be 'Completed'
        $r.WasLockedOut | Should -BeTrue
        $r.BadLogonCount | Should -Be 5
        Should -Invoke -ModuleName SupportOps Unlock-ADAccount -Times 1 -Exactly -ParameterFilter { $Identity -eq 'jsmith' -and $Server -eq 'dc01.contoso.local' }
        (Get-Content $script:audit | ConvertFrom-Json).ticket | Should -Be 'INC-20311'
    }

    It 'does nothing when the account is not locked and says what to check' {
        Mock -ModuleName SupportOps Get-ADUser {
            [pscustomobject]@{ SamAccountName = 'jsmith'; LockedOut = $false; BadLogonCount = 0; LastBadPasswordAttempt = $null; Enabled = $true; PasswordExpired = $true }
        }
        $r = Unlock-SOADAccount -Identity 'jsmith' -TicketId 'INC-1' -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Unlock-ADAccount -Times 0 -Exactly
        $r.Steps[0].Status | Should -Be 'Skipped'
        $r.Notes | Should -Contain 'Password has expired - a reset is also needed.'
    }

    It 'warns when the account is disabled (possible leaver)' {
        Mock -ModuleName SupportOps Get-ADUser {
            [pscustomobject]@{ SamAccountName = 'old'; LockedOut = $true; BadLogonCount = 3; LastBadPasswordAttempt = $null; Enabled = $false; PasswordExpired = $false }
        }
        $r = Unlock-SOADAccount -Identity 'old' -TicketId 'INC-2' -AuditLogPath $script:audit -Confirm:$false
        $r.Notes[0] | Should -Match 'DISABLED'
    }
}

Describe 'Reset-SOADPassword' {
    BeforeEach {
        $script:audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
        Mock -ModuleName SupportOps Get-ADUser { [pscustomobject]@{ SamAccountName = 'jsmith'; LockedOut = $true; Enabled = $true } }
        Mock -ModuleName SupportOps Set-ADAccountPassword { }
        Mock -ModuleName SupportOps Set-ADUser { }
        Mock -ModuleName SupportOps Unlock-ADAccount { }
        Mock -ModuleName SupportOps Set-Secret { }
    }

    It 'resets with a SecureString, forces change at next logon and unlocks' {
        $r = Reset-SOADPassword -Identity 'jsmith' -TicketId 'INC-20311' -IdentityVerifiedBy CallbackToRegisteredNumber -Unlock -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Set-ADAccountPassword -Times 1 -Exactly -ParameterFilter { $Reset -and $NewPassword -is [securestring] }
        Should -Invoke -ModuleName SupportOps Set-ADUser -Times 1 -Exactly -ParameterFilter { $ChangePasswordAtLogon -eq $true }
        Should -Invoke -ModuleName SupportOps Unlock-ADAccount -Times 1 -Exactly
        $r.TemporaryPassword | Should -BeOfType [securestring]
        $r.Status | Should -Be 'Completed'
    }

    It 'records how the caller was verified, and never the password' {
        $r = Reset-SOADPassword -Identity 'jsmith' -TicketId 'INC-3' -IdentityVerifiedBy ManagerConfirmation -AuditLogPath $script:audit -Confirm:$false
        $plain = $r.TemporaryPassword | ConvertFrom-SecureString -AsPlainText
        $log = Get-Content -LiteralPath $script:audit -Raw
        $log | Should -Match 'Identity verified by ManagerConfirmation'
        $log | Should -Not -Match ([regex]::Escape($plain))
    }

    It 'refuses to run without a recognised identity verification method' {
        { Reset-SOADPassword -Identity 'jsmith' -TicketId 'INC-4' -IdentityVerifiedBy 'CallerSoundedGenuine' -Confirm:$false } |
            Should -Throw '*IdentityVerifiedBy*'
        Should -Invoke -ModuleName SupportOps Set-ADAccountPassword -Times 0 -Exactly
    }

    It 'hands the password to the vault and does not return it when -VaultName is used' {
        $r = Reset-SOADPassword -Identity 'jsmith' -TicketId 'INC-5' -IdentityVerifiedBy InPersonWithId -VaultName 'Desk' -AuditLogPath $script:audit -Confirm:$false
        Should -Invoke -ModuleName SupportOps Set-Secret -Times 1 -Exactly -ParameterFilter { $Vault -eq 'Desk' -and $Secret -is [securestring] }
        $r.TemporaryPassword | Should -BeNullOrEmpty
    }

    It 'changes nothing with -WhatIf' {
        $r = Reset-SOADPassword -Identity 'jsmith' -TicketId 'INC-6' -IdentityVerifiedBy CallbackToRegisteredNumber -Unlock -AuditLogPath $script:audit -WhatIf
        Should -Invoke -ModuleName SupportOps Set-ADAccountPassword -Times 0 -Exactly
        Should -Invoke -ModuleName SupportOps Set-ADUser -Times 0 -Exactly
        Should -Invoke -ModuleName SupportOps Unlock-ADAccount -Times 0 -Exactly
        $r.TemporaryPassword | Should -BeNullOrEmpty
        $r.Status | Should -Be 'WhatIf'
    }
}

Describe 'Get-SOStaleADObject' {
    BeforeEach {
        Mock -ModuleName SupportOps Get-ADUser { $script:fakeUsers }
        Mock -ModuleName SupportOps Get-ADComputer { $script:fakeComputers }
    }

    It 'flags users and computers with no logon in 90 days' {
        $r = Get-SOStaleADObject -AsOf $script:asOf
        $r.SamAccountName | Should -Be @('LDN-DT-0031$', 'devans', 'bcarter', 'eruiz') -Because 'computers sort first; within a type never-used accounts come first, then longest inactive'
        $ben = $r | Where-Object SamAccountName -EQ 'bcarter'
        $ben.DaysSinceLogon | Should -Be 170
    }

    It 'does not flag a new starter who has not logged on yet' {
        (Get-SOStaleADObject -AsOf $script:asOf).SamAccountName | Should -Not -Contain 'cdubois'
    }

    It 'flags an old account that has never been used' {
        $daniel = Get-SOStaleADObject -AsOf $script:asOf | Where-Object SamAccountName -EQ 'devans'
        $daniel.NeverLoggedOn | Should -BeTrue
        $daniel.Recommendation | Should -Match 'Never used'
    }

    It 'excludes service accounts by default' {
        (Get-SOStaleADObject -AsOf $script:asOf).SamAccountName | Should -Not -Contain 'svc_backup'
        (Get-SOStaleADObject -AsOf $script:asOf -ExcludePattern '^$').SamAccountName | Should -Contain 'svc_backup'
    }

    It 'only queries enabled objects' {
        $null = Get-SOStaleADObject -AsOf $script:asOf -ObjectType User
        Should -Invoke -ModuleName SupportOps Get-ADUser -ParameterFilter { $Filter -eq 'Enabled -eq $true' }
        Should -Invoke -ModuleName SupportOps Get-ADComputer -Times 0 -Exactly
    }

    It 'honours a shorter threshold' {
        (Get-SOStaleADObject -AsOf $script:asOf -ObjectType Computer -DaysInactive 30).SamAccountName |
            Should -Be @('LDN-DT-0031$', 'MAD-LT-0099$')
    }

    It 'writes a CSV report' {
        $path = Join-Path $TestDrive 'stale.csv'
        $null = Get-SOStaleADObject -AsOf $script:asOf -ReportPath $path
        $rows = Import-Csv -LiteralPath $path
        $rows.Count | Should -Be 4
        $rows[0].PSObject.Properties.Name | Should -Contain 'Recommendation'
    }

    It 'writes an HTML report with values encoded' {
        $path = Join-Path $TestDrive 'stale.html'
        $null = Get-SOStaleADObject -AsOf $script:asOf -ReportPath $path
        $html = Get-Content -LiteralPath $path -Raw
        $html | Should -Match 'Elena &lt;b&gt;Ruiz&lt;/b&gt;'
        $html | Should -Not -Match '<b>Ruiz</b>'
        $html | Should -Match 'Report only: nothing has been disabled'
    }

    It 'rejects an unsupported report format' {
        { Get-SOStaleADObject -AsOf $script:asOf -ReportPath (Join-Path $TestDrive 'x.xlsx') } | Should -Throw '*.csv or .html*'
    }
}
