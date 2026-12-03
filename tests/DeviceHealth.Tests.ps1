BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../src/SupportOps/SupportOps.psd1') -Force
    $script:fixtures = Join-Path $PSScriptRoot 'fixtures'
    $script:asOf = [datetime]::Parse('2026-11-20T09:00:00Z').ToUniversalTime()

    function Get-FixtureHealth([string] $Name, [hashtable] $Extra = @{}) {
        Get-SODeviceHealth -RawDataPath (Join-Path $script:fixtures $Name) -AsOf $script:asOf @Extra
    }
    function Get-Check($Health, [string] $Check) {
        $Health.Checks | Where-Object Check -EQ $Check | Select-Object -First 1
    }
}

Describe 'ConvertTo-SODeviceHealth with an unhealthy Windows laptop' {
    BeforeAll {
        $script:h = Get-FixtureHealth 'device-raw-unhealthy.json'
    }

    It 'is Fail overall' {
        $script:h.OverallStatus | Should -Be 'Fail'
        $script:h.ComputerName | Should -Be 'LDN-LT-0457'
    }

    It 'fails the C: drive at 5.7% free and passes D:' {
        (Get-Check $script:h 'Free space C:').Status | Should -Be 'Fail'
        (Get-Check $script:h 'Free space C:').Value | Should -Be '13.5 GB free of 237.8 GB (5.7%)'
        (Get-Check $script:h 'Free space D:').Status | Should -Be 'Pass'
    }

    It 'warns about 22 days of uptime and a pending reboot' {
        $script:h.UptimeDays | Should -Be 22.1
        (Get-Check $script:h 'Uptime').Status | Should -Be 'Warn'
        (Get-Check $script:h 'Pending reboot').Value | Should -Be 'Component Based Servicing, Windows Update'
    }

    It 'fails Windows Update when the last update is 71 days old' {
        $wu = Get-Check $script:h 'Windows Update'
        $wu.Status | Should -Be 'Fail'
        $wu.Value | Should -Match '71 days ago; 3 pending'
    }

    It 'fails BitLocker when protection on the OS drive is suspended' {
        $bl = Get-Check $script:h 'BitLocker C:'
        $bl.Status | Should -Be 'Fail'
        $bl.Advice | Should -Match 'resume protection'
    }

    It 'warns on 5-day-old Defender signatures but passes real-time protection' {
        (Get-Check $script:h 'Defender signatures').Status | Should -Be 'Warn'
        (Get-Check $script:h 'Real-time protection').Status | Should -Be 'Pass'
    }

    It 'uses the interface that has a gateway and ignores the disconnected one' {
        (Get-Check $script:h 'IP address').Value | Should -Be 'Wi-Fi: 192.168.1.47 via 192.168.1.1'
    }

    It 'lists processes by CPU time with memory in MB' {
        $script:h.TopProcesses[0].Name | Should -Be 'Teams'
        $script:h.TopProcesses[0].MemoryMB | Should -Be 1229
    }
}

Describe 'ConvertTo-SODeviceHealth with a healthy laptop' {
    It 'passes every check' {
        $h = Get-FixtureHealth 'device-raw-healthy.json'
        $h.OverallStatus | Should -Be 'Pass'
        @($h.Checks | Where-Object Status -NE 'Pass') | Should -HaveCount 0
    }
}

Describe 'ConvertTo-SODeviceHealth thresholds and edge cases' {
    It 'lets the team set its own disk threshold' {
        $h = Get-FixtureHealth 'device-raw-unhealthy.json' @{ }
        $raw = Get-Content (Join-Path $script:fixtures 'device-raw-unhealthy.json') -Raw | ConvertFrom-Json
        $strict = ConvertTo-SODeviceHealth -RawData $raw -AsOf $script:asOf -DiskWarnPercent 70 -DiskFailPercent 4
        (Get-Check $strict 'Free space C:').Status | Should -Be 'Warn'
        (Get-Check $strict 'Free space D:').Status | Should -Be 'Warn'
        (Get-Check $h 'Free space C:').Status | Should -Be 'Fail'
    }

    It 'marks Windows-only checks NotApplicable on Linux instead of failing them' {
        $h = Get-FixtureHealth 'device-raw-linux.json'
        (Get-Check $h 'Pending reboot').Status | Should -Be 'NotApplicable'
        (Get-Check $h 'Disk encryption').Status | Should -Be 'NotApplicable'
        (Get-Check $h 'DNS servers').Status | Should -Be 'Warn'
        (Get-Check $h 'Free space /').Status | Should -Be 'Fail'
    }

    It 'reports Unknown (not Pass) when BitLocker could not be read' {
        $raw = Get-Content (Join-Path $script:fixtures 'device-raw-healthy.json') -Raw | ConvertFrom-Json
        $raw.BitLocker = $null
        $h = ConvertTo-SODeviceHealth -RawData $raw -AsOf $script:asOf
        (Get-Check $h 'BitLocker').Status | Should -Be 'Unknown'
        $h.OverallStatus | Should -Be 'Warn'
    }

    It 'detects a DHCP failure (169.254.x.x and no gateway)' {
        $raw = Get-Content (Join-Path $script:fixtures 'device-raw-healthy.json') -Raw | ConvertFrom-Json
        $raw.Network = @([pscustomobject]@{ InterfaceAlias = 'Ethernet'; Status = 'Up'; IPv4Address = @('169.254.33.7'); IPv4DefaultGateway = @(); DNSServer = @() })
        $check = Get-Check (ConvertTo-SODeviceHealth -RawData $raw -AsOf $script:asOf) 'IP address'
        $check.Status | Should -Be 'Fail'
        $check.Advice | Should -Match 'DHCP failed'
    }

    It 'fails when antivirus is turned off' {
        $raw = Get-Content (Join-Path $script:fixtures 'device-raw-healthy.json') -Raw | ConvertFrom-Json
        $raw.Defender.AntivirusEnabled = $false
        (Get-Check (ConvertTo-SODeviceHealth -RawData $raw -AsOf $script:asOf) 'Defender antivirus').Status | Should -Be 'Fail'
    }
}

Describe 'Export-SODeviceHealthReport' {
    BeforeAll {
        $script:h = Get-FixtureHealth 'device-raw-unhealthy.json'
    }

    It 'writes a self-contained HTML report with failures listed first' {
        $path = Join-Path $TestDrive 'health.html'
        $file = $script:h | Export-SODeviceHealthReport -Path $path -TicketId 'INC-20417'
        $file.Name | Should -Be 'health.html'
        $html = Get-Content -LiteralPath $path -Raw
        $html | Should -Match 'Device health: LDN-LT-0457'
        $html | Should -Match 'Ticket INC-20417'
        $html | Should -Not -Match '<script'
        $html | Should -Not -Match 'https?://'
        $html.IndexOf('>Fail<') | Should -BeLessThan $html.IndexOf('>Pass<')
    }

    It 'HTML-encodes values that come from the device' {
        $raw = Get-Content (Join-Path $script:fixtures 'device-raw-unhealthy.json') -Raw | ConvertFrom-Json
        $raw.Processes += [pscustomobject]@{ Name = '<script>alert(1)</script>'; Id = 6666; CPU = 12.0; WorkingSet64 = 10485760 }
        $path = Join-Path $TestDrive 'health2.html'
        $null = ConvertTo-SODeviceHealth -RawData $raw -AsOf $script:asOf | Export-SODeviceHealthReport -Path $path
        Get-Content -LiteralPath $path -Raw | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt;'
    }

    It 'writes JSON that round-trips' {
        $path = Join-Path $TestDrive 'health.json'
        $null = $script:h | Export-SODeviceHealthReport -Path $path
        $back = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $back.OverallStatus | Should -Be 'Fail'
        @($back.Checks).Count | Should -Be @($script:h.Checks).Count
    }
}

Describe 'Get-SODeviceHealth on the machine running the tests' {
    It 'collects live data on any OS without throwing' {
        $h = Get-SODeviceHealth -TopProcessCount 3
        $h.PSObject.TypeNames | Should -Contain 'SupportOps.DeviceHealth'
        $h.Platform | Should -BeIn 'Windows', 'Linux', 'macOS'
        @($h.Checks).Count | Should -BeGreaterThan 3
        @($h.TopProcesses).Count | Should -BeLessOrEqual 3
    }
}
