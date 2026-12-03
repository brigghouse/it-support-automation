BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../src/SupportOps/SupportOps.psd1') -Force
    $script:fixtures = Join-Path $PSScriptRoot 'fixtures'
}

Describe 'Traceroute parsing' {
    It 'parses Windows tracert output, including a silent hop' {
        $lines = Get-Content -LiteralPath (Join-Path $script:fixtures 'tracert-windows.txt')
        $hops = InModuleScope SupportOps -Parameters @{ Lines = $lines } { param($Lines) ConvertFrom-SOTraceRouteOutput -Line $Lines }
        $hops.Count | Should -Be 6
        $hops[0].Address | Should -Be '192.168.1.1'
        $hops[0].LatencyMs | Should -Be 1.3
        $hops[2].TimedOut | Should -BeTrue
        $hops[5].Address | Should -Be '20.190.159.2'
    }

    It 'summarises a route that reached the target' {
        $lines = Get-Content -LiteralPath (Join-Path $script:fixtures 'tracert-windows.txt')
        $s = InModuleScope SupportOps -Parameters @{ Lines = $lines } {
            param($Lines)
            Get-SOTraceRouteSummary -Hops @(ConvertFrom-SOTraceRouteOutput -Line $Lines) -TargetAddress '20.190.159.2'
        }
        $s.ReachedTarget | Should -BeTrue
        $s.TrailingTimeouts | Should -Be 0
        $s.SlowestHop | Should -Match '^6 '
    }

    It 'pinpoints where a Linux traceroute stops' {
        $lines = Get-Content -LiteralPath (Join-Path $script:fixtures 'traceroute-linux-blocked.txt')
        $s = InModuleScope SupportOps -Parameters @{ Lines = $lines } {
            param($Lines)
            Get-SOTraceRouteSummary -Hops @(ConvertFrom-SOTraceRouteOutput -Line $Lines) -TargetAddress '203.0.113.10'
        }
        $s.ReachedTarget | Should -BeFalse
        $s.LastRespondingHop | Should -Be '3 (198.51.100.7)'
        $s.TrailingTimeouts | Should -Be 3
        $s.Text | Should -Match 'stops after hop 3'
    }
}

Describe 'WinHTTP proxy parsing' {
    It 'recognises a direct connection' {
        $text = Get-Content -LiteralPath (Join-Path $script:fixtures 'netsh-proxy-direct.txt') -Raw
        $p = InModuleScope SupportOps -Parameters @{ T = $text } { param($T) ConvertFrom-SONetshProxyOutput -Text $T }
        $p.Proxy | Should -BeNullOrEmpty
    }

    It 'reads the proxy server and bypass list' {
        $text = Get-Content -LiteralPath (Join-Path $script:fixtures 'netsh-proxy-set.txt') -Raw
        $p = InModuleScope SupportOps -Parameters @{ T = $text } { param($T) ConvertFrom-SONetshProxyOutput -Text $T }
        $p.Proxy | Should -Be 'proxy.contoso.local:8080'
        $p.Bypass | Should -Be '*.contoso.local;<local>'
    }
}

Describe 'Connectivity diagnosis rules' {
    BeforeAll {
        function Invoke-Diagnosis([hashtable] $Arguments) {
            @(InModuleScope SupportOps -Parameters @{ A = $Arguments } { param($A) Get-SOConnectivityDiagnosis @A })
        }
        $script:okPing = [pscustomobject]@{ Received = 4; Sent = 4 }
        $script:noPing = [pscustomobject]@{ Received = 0; Sent = 4 }
        $script:dnsOk = @([pscustomobject]@{ Name = 'a'; Resolved = $true }, [pscustomobject]@{ Name = 'b'; Resolved = $true })
        $script:dnsBad = @([pscustomobject]@{ Name = 'a'; Resolved = $false }, [pscustomobject]@{ Name = 'b'; Resolved = $false })
        $script:tcpOk = @([pscustomobject]@{ ComputerName = 'a'; Port = 443; Open = $true })
        $script:tcpBad = @([pscustomobject]@{ ComputerName = 'a'; Port = 443; Open = $false })
    }

    It 'no gateway -> not connected' {
        @(Invoke-Diagnosis @{ Gateway = $null; GatewayPing = $null; Dns = @(); Tcp = @() })[0] | Should -Match 'not connected'
    }
    It 'gateway silent and no DNS -> local network' {
        @(Invoke-Diagnosis @{ Gateway = '192.168.1.1'; GatewayPing = $script:noPing; Dns = $script:dnsBad; Tcp = @() })[0] | Should -Match 'local network problem'
    }
    It 'gateway fine and no DNS -> DNS problem' {
        @(Invoke-Diagnosis @{ Gateway = '192.168.1.1'; GatewayPing = $script:okPing; Dns = $script:dnsBad; Tcp = @() })[0] | Should -Match 'DNS problem'
    }
    It 'DNS fine, TCP blocked, proxy set -> proxy' {
        $proxy = @([pscustomobject]@{ Source = 'WinINET PAC'; Proxy = 'http://pac.contoso.local/proxy.pac' })
        (Invoke-Diagnosis @{ Gateway = '10.0.0.1'; GatewayPing = $script:okPing; Dns = $script:dnsOk; Tcp = $script:tcpBad; Proxy = $proxy }) -join ' ' | Should -Match 'proxy is configured \(WinINET PAC\)'
    }
    It 'DNS fine, TCP blocked, no proxy -> firewall or captive portal' {
        (Invoke-Diagnosis @{ Gateway = '10.0.0.1'; GatewayPing = $script:okPing; Dns = $script:dnsOk; Tcp = $script:tcpBad }) -join ' ' | Should -Match 'captive portal'
    }
    It 'gateway ignores ping but everything else works -> healthy, with a note' {
        $d = Invoke-Diagnosis @{ Gateway = '10.0.0.1'; GatewayPing = $script:noPing; Dns = $script:dnsOk; Tcp = $script:tcpOk }
        $d[0] | Should -Match 'many routers block ping'
        $d[1] | Should -Match 'looks healthy'
    }
    It 'everything works -> look at the app or account' {
        (Invoke-Diagnosis @{ Gateway = '10.0.0.1'; GatewayPing = $script:okPing; Dns = $script:dnsOk; Tcp = $script:tcpOk }) | Should -Match 'account'
    }
    It 'one service failing -> check its status page' {
        $tcp = @($script:tcpOk[0], [pscustomobject]@{ ComputerName = 'b'; Port = 443; Open = $false })
        (Invoke-Diagnosis @{ Gateway = '10.0.0.1'; GatewayPing = $script:okPing; Dns = $script:dnsOk; Tcp = $tcp }) -join ' ' | Should -Match 'Service health'
    }
}

Describe 'Test-SOConnectivity' {
    BeforeEach {
        Mock -ModuleName SupportOps Get-SODefaultGateway { '192.168.1.1' }
        Mock -ModuleName SupportOps Test-SOPing { [pscustomobject]@{ Target = $Target; Sent = 4; Received = 4; LossPercent = 0; AverageMs = 2.1 } }
        Mock -ModuleName SupportOps Resolve-SODnsName { @('20.190.159.2') }
        Mock -ModuleName SupportOps Test-SOTcpPort { [pscustomobject]@{ ComputerName = $ComputerName; Port = $Port; Open = $true; ElapsedMs = 25; Error = '' } }
        Mock -ModuleName SupportOps Get-SOProxySetting { }
        Mock -ModuleName SupportOps Invoke-SOTraceRoute { }
    }

    It 'tests every target on every port and passes when all is well' {
        $r = Test-SOConnectivity -Target 'login.microsoftonline.com', 'outlook.office365.com' -Port 443, 80
        $r.OverallStatus | Should -Be 'Pass'
        Should -Invoke -ModuleName SupportOps Test-SOTcpPort -Times 4 -Exactly
        @($r.Checks | Where-Object Layer -EQ 'TCP').Count | Should -Be 4
        $r.Diagnosis[0] | Should -Match 'looks healthy'
        Should -Invoke -ModuleName SupportOps Invoke-SOTraceRoute -Times 0 -Exactly
    }

    It 'does not try TCP for a name that did not resolve' {
        Mock -ModuleName SupportOps Resolve-SODnsName { throw 'No such host is known.' } -ParameterFilter { $Name -eq 'intranet.contoso.local' }
        $r = Test-SOConnectivity -Target 'login.microsoftonline.com', 'intranet.contoso.local'
        Should -Invoke -ModuleName SupportOps Test-SOTcpPort -Times 1 -Exactly
        ($r.Checks | Where-Object { $_.Layer -eq 'DNS' -and $_.Status -eq 'Fail' }).Detail | Should -Be 'No such host is known.'
        $r.Diagnosis -join ' ' | Should -Match 'split-DNS/VPN'
        $r.OverallStatus | Should -Be 'Fail'
    }

    It 'reports a proxy and blames it when TCP fails' {
        Mock -ModuleName SupportOps Test-SOTcpPort { [pscustomobject]@{ ComputerName = $ComputerName; Port = $Port; Open = $false; ElapsedMs = 3000; Error = 'Timed out after 3000 ms' } }
        Mock -ModuleName SupportOps Get-SOProxySetting { [pscustomobject]@{ Source = 'WinHTTP'; Proxy = 'proxy.contoso.local:8080'; Bypass = $null } }
        $r = Test-SOConnectivity
        ($r.Checks | Where-Object Layer -EQ 'Proxy').Detail | Should -Be 'proxy.contoso.local:8080'
        $r.Diagnosis -join ' ' | Should -Match 'proxy is configured'
    }

    It 'adds a traceroute summary when asked' {
        Mock -ModuleName SupportOps Invoke-SOTraceRoute {
            @(
                [pscustomobject]@{ Hop = 1; Address = '192.168.1.1'; LatencyMs = 1; TimedOut = $false }
                [pscustomobject]@{ Hop = 2; Address = '20.190.159.2'; LatencyMs = 14; TimedOut = $false }
            )
        }
        $r = Test-SOConnectivity -Target 'login.microsoftonline.com' -IncludeTraceRoute
        $r.TraceRoute.ReachedTarget | Should -BeTrue
        ($r.Checks | Where-Object Layer -EQ 'Route').Status | Should -Be 'Pass'
    }

    It 'fails clearly with no gateway' {
        Mock -ModuleName SupportOps Get-SODefaultGateway { $null }
        Mock -ModuleName SupportOps Resolve-SODnsName { throw 'No such host is known.' }
        $r = Test-SOConnectivity
        $r.OverallStatus | Should -Be 'Fail'
        $r.Diagnosis[0] | Should -Match 'not connected'
        Should -Invoke -ModuleName SupportOps Test-SOPing -Times 0 -Exactly
    }
}

Describe 'Network primitives (real sockets, no internet needed)' {
    It 'reports a closed local TCP port as not open' {
        $r = InModuleScope SupportOps { Test-SOTcpPort -ComputerName '127.0.0.1' -Port 9 -TimeoutMs 1000 }
        $r.Open | Should -BeFalse
    }

    It 'reports an open local TCP port' {
        $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
        $listener.Start()
        try {
            $port = $listener.LocalEndpoint.Port
            $r = InModuleScope SupportOps -Parameters @{ P = $port } { param($P) Test-SOTcpPort -ComputerName '127.0.0.1' -Port $P -TimeoutMs 2000 }
            $r.Open | Should -BeTrue
        }
        finally { $listener.Stop() }
    }

    It 'resolves localhost' {
        InModuleScope SupportOps { Resolve-SODnsName -Name 'localhost' } | Should -Not -BeNullOrEmpty
    }
}
