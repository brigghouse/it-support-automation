BeforeDiscovery {
    $root = Join-Path $PSScriptRoot '..'
    $baselinePath = Join-Path $root 'intune/baseline-requirements.json'
    $script:requirementIds = @((Get-Content -LiteralPath $baselinePath -Raw | ConvertFrom-Json).requirements | ForEach-Object { @{ Id = $_.id } })
    $script:policyFiles = @(Get-ChildItem -Path (Join-Path $root 'intune') -Recurse -Filter '*.json' |
            Where-Object Name -NE 'baseline-requirements.json' | ForEach-Object { @{ Path = $_.FullName; Name = $_.Name } })
}

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../src/SupportOps/SupportOps.psd1') -Force
    $script:root = Join-Path $PSScriptRoot '..'
    $script:baseline = Join-Path $script:root 'intune/baseline-requirements.json'
    $script:results = @(Test-SOIntunePolicyBaseline -PolicyPath (Join-Path $script:root 'intune') -BaselinePath $script:baseline)
}

Describe 'Intune policy exports' {
    It '<Name> is valid JSON in Graph export format' -ForEach $script:policyFiles {
        $json = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -AsHashtable
        $json['@odata.type'] | Should -Match '^#microsoft\.graph\.windows10'
        $json['displayName'] | Should -Match '^WIN - '
        $json.ContainsKey('id') | Should -BeFalse -Because 'exports in the repo are templates; the tenant assigns IDs'
    }
}

Describe 'Windows security baseline' {
    It 'requirement <Id> is met' -ForEach $script:requirementIds {
        $r = @($script:results | Where-Object Id -EQ $Id)
        $r | Should -Not -BeNullOrEmpty
        foreach ($item in $r) {
            $item.Pass | Should -BeTrue -Because "$($item.Setting) should be $($item.Expected) ($($item.Reason)); found '$($item.Actual)' in $($item.Policy)"
        }
    }

    It 'covers BitLocker, Defender, firewall and password settings' {
        $prefixes = $script:results.Id | ForEach-Object { ($_ -split '-')[0] } | Sort-Object -Unique
        $prefixes | Should -Be @('BL', 'CMP', 'DEF', 'FW', 'PWD')
    }
}

Describe 'Test-SOIntunePolicyBaseline catches drift' {
    BeforeAll {
        $fixtures = Join-Path $PSScriptRoot 'fixtures'
        $script:weak = @(Test-SOIntunePolicyBaseline -BaselinePath $script:baseline -PolicyPath @(
                (Join-Path $script:root 'intune/compliance/windows-compliance-baseline.json'),
                (Join-Path $fixtures 'intune-weakened-endpoint-protection.json'),
                (Join-Path $fixtures 'intune-weakened-device-restrictions.json')
            ))
    }

    It 'flags exactly the settings that were weakened' {
        ($script:weak | Where-Object { -not $_.Pass }).Id | Sort-Object | Should -Be @('BL-04', 'DEF-02', 'DEF-03', 'FW-03', 'PWD-03')
    }

    It 'reports a missing setting as (not set)' {
        ($script:weak | Where-Object Id -EQ 'DEF-03').Actual | Should -Be '(not set)'
    }

    It 'fails a requirement when no policy of that type exists' {
        $only = @(Test-SOIntunePolicyBaseline -BaselinePath $script:baseline -PolicyPath (Join-Path $script:root 'intune/compliance'))
        ($only | Where-Object Id -EQ 'FW-01').Reason | Should -Match 'No policy of type'
    }
}
