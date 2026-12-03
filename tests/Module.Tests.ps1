BeforeDiscovery {
    $manifest = Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot '../src/SupportOps/SupportOps.psd1')
    $script:exported = @($manifest.FunctionsToExport | ForEach-Object { @{ Name = $_ } })
    $script:changing = @(
        'New-SOUser', 'Set-SOUserMove', 'Disable-SOUserLeaver', 'Unlock-SOADAccount', 'Reset-SOADPassword'
    ) | ForEach-Object { @{ Name = $_ } }
}

BeforeAll {
    $script:manifestPath = Join-Path $PSScriptRoot '../src/SupportOps/SupportOps.psd1'
    Import-Module $script:manifestPath -Force
}

Describe 'Module manifest' {
    It 'is valid' {
        { Test-ModuleManifest -Path $script:manifestPath -ErrorAction Stop } | Should -Not -Throw
    }

    It 'exports exactly the functions declared in the manifest' {
        $declared = (Import-PowerShellDataFile -Path $script:manifestPath).FunctionsToExport | Sort-Object
        (Get-Command -Module SupportOps -CommandType Function).Name | Sort-Object | Should -Be $declared
    }

    It 'imports without Microsoft.Graph, ExchangeOnlineManagement or ActiveDirectory installed' {
        (Get-Module SupportOps).RequiredModules | Should -BeNullOrEmpty
    }
}

Describe 'Exported function <Name>' -ForEach $script:exported {
    BeforeAll {
        $script:help = Get-Help -Name $Name -Full
    }

    It 'has a synopsis' {
        $script:help.Synopsis | Should -Not -BeNullOrEmpty
        $script:help.Synopsis | Should -Not -Match "^\s*$Name"
    }

    It 'has at least one example' {
        @($script:help.Examples.Example).Count | Should -BeGreaterThan 0
    }
}

Describe 'State-changing function <Name>' -ForEach $script:changing {
    It 'supports -WhatIf and -Confirm' {
        $meta = [System.Management.Automation.CommandMetadata]::new((Get-Command -Name $Name))
        $meta.SupportsShouldProcess | Should -BeTrue
    }

    It 'requires a ticket reference' {
        (Get-Command -Name $Name).Parameters['TicketId'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -Contain $true
    }
}

Describe 'Source hygiene' {
    BeforeAll {
        $script:sourceFiles = Get-ChildItem -Path (Join-Path $PSScriptRoot '../src') -Recurse -Filter '*.ps1'
    }

    It 'never uses Write-Host (output must be objects that can be piped and tested)' {
        $script:sourceFiles | Select-String -Pattern '\bWrite-Host\b' | Should -BeNullOrEmpty
    }

    It 'never converts a password with ConvertTo-SecureString -AsPlainText' {
        $script:sourceFiles | Select-String -Pattern 'ConvertTo-SecureString.+-AsPlainText' | Should -BeNullOrEmpty
    }
}

Describe 'Common helpers' {
    It 'generates passwords that meet complexity rules and avoid look-alike characters' {
        InModuleScope SupportOps {
            1..50 | ForEach-Object {
                $plain = ConvertFrom-SOSecureString -SecureString (New-SOTemporaryPassword)
                $plain.Length | Should -Be 16
                $plain | Should -MatchExactly '[A-Z]'
                $plain | Should -MatchExactly '[a-z]'
                $plain | Should -Match '[0-9]'
                $plain | Should -Match '[!#$%*+\-=?@]'
                $plain | Should -Not -MatchExactly '[0O1lI]'
            }
        }
    }

    It 'does not repeat passwords' {
        InModuleScope SupportOps {
            $set = 1..200 | ForEach-Object { ConvertFrom-SOSecureString -SecureString (New-SOTemporaryPassword) } | Sort-Object -Unique
            @($set).Count | Should -Be 200
        }
    }

    It 'refuses to write secret-looking keys to the audit log' {
        InModuleScope SupportOps -Parameters @{ P = (Join-Path $TestDrive 'a.jsonl') } {
            param($P)
            $common = @{ Action = 'x'; Target = 'y'; TicketId = 'T'; Result = 'Success'; Path = $P }
            { Write-SOAuditLog @common -Detail @{ tempPassword = 'abc' } } | Should -Throw '*Refusing*'
            { Write-SOAuditLog @common -Detail @{ note = (New-SOTemporaryPassword) } } | Should -Throw '*SecureString*'
        }
    }

    It 'turns accented and hyphenated names into ASCII' -ForEach @(
        @{ In = 'Núñez García'; Out = 'nunezgarcia' }
        @{ In = "O'Brien"; Out = 'obrien' }
        @{ In = 'Sánchez-Vicario'; Out = 'sanchez-vicario' }
        @{ In = 'Zoë'; Out = 'zoe' }
    ) {
        InModuleScope SupportOps -Parameters @{ I = $In } { param($I) ConvertTo-SOAsciiName -Name $I } | Should -Be $Out
    }

    It 'rejects a department map without _AllStaff' {
        $bad = Join-Path $TestDrive 'map.json'
        '{ "Finance": { "Groups": ["SG-Finance"] } }' | Set-Content -LiteralPath $bad
        InModuleScope SupportOps -Parameters @{ P = $bad } {
            param($P)
            $mapParams = @{ Path = $P }
            { Get-SODepartmentMap @mapParams } | Should -Throw '*_AllStaff*'
        }
    }
}
