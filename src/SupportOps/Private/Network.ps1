function Resolve-SODnsName {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $Name)
    [System.Net.Dns]::GetHostAddresses($Name) | ForEach-Object { $_.ToString() }
}

function Get-SODefaultGateway {
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $nic = Get-SONetworkSnapshot | Where-Object { $_.Status -eq 'Up' -and @($_.IPv4DefaultGateway).Count -gt 0 } | Select-Object -First 1
    if ($nic) { return @($nic.IPv4DefaultGateway)[0] }
    return $null
}

function Test-SOPing {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string] $Target,
        [int] $Count = 4
    )
    $replies = @(Test-Connection -TargetName $Target -Count $Count -TimeoutSeconds 2 -ErrorAction SilentlyContinue)
    $ok = @($replies | Where-Object { $_.Status -eq 'Success' })
    [pscustomobject]@{
        Target      = $Target
        Sent        = $Count
        Received    = $ok.Count
        LossPercent = [math]::Round((($Count - $ok.Count) / $Count) * 100, 0)
        AverageMs   = if ($ok.Count -gt 0) { [math]::Round(($ok | Measure-Object -Property Latency -Average).Average, 1) } else { $null }
    }
}

function Test-SOTcpPort {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string] $ComputerName,
        [Parameter(Mandatory)] [int] $Port,
        [int] $TimeoutMs = 3000
    )
    $client = [System.Net.Sockets.TcpClient]::new()
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $task = $client.ConnectAsync($ComputerName, $Port)
        $completed = $task.Wait($TimeoutMs)
        $open = $completed -and $client.Connected
        $err = if (-not $completed) { "Timed out after $TimeoutMs ms" } elseif (-not $open) { 'Refused' } else { '' }
    }
    catch {
        $open = $false
        $err = $_.Exception.GetBaseException().Message
    }
    finally {
        $sw.Stop()
        $client.Dispose()
    }
    [pscustomobject]@{ ComputerName = $ComputerName; Port = $Port; Open = [bool]$open; ElapsedMs = $sw.ElapsedMilliseconds; Error = $err }
}

function ConvertFrom-SONetshProxyOutput {
    <#
    .SYNOPSIS
        Parses 'netsh winhttp show proxy' output (English locale).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Text)

    if ($Text -match '(?im)Direct access \(no proxy server\)') {
        return [pscustomobject]@{ Source = 'WinHTTP'; Proxy = $null; Bypass = $null }
    }
    $proxy = if ($Text -match '(?im)^\s*Proxy Server\(s\)\s*:\s*(.+?)\s*$') { $Matches[1] } else { $null }
    $bypass = if ($Text -match '(?im)^\s*Bypass List\s*:\s*(.+?)\s*$') { $Matches[1] } else { $null }
    if ($bypass -eq '(none)') { $bypass = $null }
    [pscustomobject]@{ Source = 'WinHTTP'; Proxy = $proxy; Bypass = $bypass }
}

function Get-SOProxySetting {
    <#
    .SYNOPSIS
        Every proxy source a support engineer usually has to check, in one list.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    foreach ($name in 'HTTPS_PROXY', 'HTTP_PROXY', 'https_proxy', 'http_proxy') {
        $value = [System.Environment]::GetEnvironmentVariable($name)
        if ($value) {
            [pscustomobject]@{ Source = "Environment:$name"; Proxy = $value; Bypass = [System.Environment]::GetEnvironmentVariable('NO_PROXY') }
            break
        }
    }

    if ($IsWindows) {
        $inet = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
        if ($inet) {
            if ($inet.PSObject.Properties['AutoConfigURL'] -and $inet.AutoConfigURL) {
                [pscustomobject]@{ Source = 'WinINET PAC'; Proxy = $inet.AutoConfigURL; Bypass = $null }
            }
            if ($inet.PSObject.Properties['ProxyEnable'] -and $inet.ProxyEnable -eq 1) {
                [pscustomobject]@{ Source = 'WinINET'; Proxy = $inet.ProxyServer; Bypass = $inet.ProxyOverride }
            }
        }
        $netsh = (& netsh.exe winhttp show proxy 2>$null) -join "`n"
        $winhttp = ConvertFrom-SONetshProxyOutput -Text $netsh
        if ($winhttp.Proxy) { $winhttp }
    }
}

function ConvertFrom-SOTraceRouteOutput {
    <#
    .SYNOPSIS
        Parses Windows 'tracert -d' or Linux/macOS 'traceroute -n' text into hop objects.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [AllowEmptyString()] [string[]] $Line)

    foreach ($l in $Line) {
        if ($l -notmatch '^\s*(\d+)\s+(.*)$') { continue }
        $hop = [int]$Matches[1]
        $rest = $Matches[2]
        $address = if ($rest -match '(\d{1,3}(?:\.\d{1,3}){3})') { $Matches[1] } else { $null }
        $times = @([regex]::Matches($rest, '<?(\d+(?:\.\d+)?)\s*ms') | ForEach-Object { [double]$_.Groups[1].Value })
        [pscustomobject]@{
            Hop       = $hop
            Address   = $address
            LatencyMs = if ($times.Count -gt 0) { [math]::Round(($times | Measure-Object -Average).Average, 1) } else { $null }
            TimedOut  = -not $address
        }
    }
}

function Invoke-SOTraceRoute {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string] $Target,
        [int] $MaxHops = 20
    )
    if ($IsWindows) {
        $text = & tracert.exe -d -h $MaxHops -w 1000 $Target 2>&1
    }
    elseif (Get-Command -Name traceroute -ErrorAction SilentlyContinue) {
        $text = & traceroute -n -m $MaxHops -w 1 -q 3 $Target 2>&1
    }
    else {
        throw 'traceroute is not installed (apt install traceroute / it ships with macOS).'
    }
    ConvertFrom-SOTraceRouteOutput -Line @($text | ForEach-Object { "$_" })
}

function Get-SOTraceRouteSummary {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Hops,
        [string[]] $TargetAddress = @()
    )
    $hopsArray = @($Hops)
    $answered = @($hopsArray | Where-Object { -not $_.TimedOut })
    $last = $answered | Select-Object -Last 1
    $reached = [bool]($last -and $TargetAddress -contains $last.Address)
    $firstSilent = $hopsArray | Where-Object TimedOut | Select-Object -First 1
    $slowest = $answered | Where-Object { $null -ne $_.LatencyMs } | Sort-Object -Property LatencyMs -Descending | Select-Object -First 1

    # A run of timeouts at the end means the path stops there; isolated silent
    # hops in the middle are normal (routers that do not answer ICMP/UDP).
    $trailingTimeouts = 0
    for ($i = $hopsArray.Count - 1; $i -ge 0 -and $hopsArray[$i].TimedOut; $i--) { $trailingTimeouts++ }

    [pscustomobject]@{
        HopCount          = $hopsArray.Count
        ReachedTarget     = $reached
        LastRespondingHop = if ($last) { "$($last.Hop) ($($last.Address))" } else { $null }
        FirstSilentHop    = if ($firstSilent) { $firstSilent.Hop } else { $null }
        TrailingTimeouts  = $trailingTimeouts
        SlowestHop        = if ($slowest) { "$($slowest.Hop) ($($slowest.Address), $($slowest.LatencyMs) ms)" } else { $null }
        Text              = if ($reached) {
            "Reached target in $($hopsArray.Count) hops; slowest hop $($slowest.Hop) at $($slowest.LatencyMs) ms."
        }
        elseif ($last) {
            "Path stops after hop $($last.Hop) ($($last.Address)); $trailingTimeouts silent hop(s) after it. Problem is at or beyond that point."
        }
        else {
            'No hop answered: blocked at the first router or traceroute traffic is filtered.'
        }
    }
}

function Get-SOConnectivityDiagnosis {
    <#
    .SYNOPSIS
        Turns raw check results into a plain-English next step. Pure function, unit-tested.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowNull()] [string] $Gateway,
        [AllowNull()] [object] $GatewayPing,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Dns,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]] $Tcp,
        [AllowEmptyCollection()] [object[]] $Proxy = @()
    )

    $out = [System.Collections.Generic.List[string]]::new()
    $dnsOk = @($Dns | Where-Object Resolved)
    $tcpOk = @($Tcp | Where-Object Open)
    $gatewayAnswers = $GatewayPing -and $GatewayPing.Received -gt 0

    if (-not $Gateway) {
        $out.Add('No default gateway: the device is not connected to a network. Check Wi-Fi/cable, airplane mode and the network adapter.')
        return $out.ToArray()
    }
    if (-not $gatewayAnswers -and $dnsOk.Count -eq 0) {
        $out.Add("Gateway $Gateway does not answer and no names resolve: local network problem (Wi-Fi signal, cable, home router). Ask the user to restart the router or try another network.")
        return $out.ToArray()
    }
    if (-not $gatewayAnswers) {
        $out.Add("Gateway $Gateway does not answer ping but DNS works: many routers block ping, so this alone is not a fault.")
    }
    if ($Dns.Count -gt 0 -and $dnsOk.Count -eq 0) {
        $out.Add('Gateway is reachable but no names resolve: DNS problem. Check DNS servers (ipconfig /all), VPN DNS settings, then ipconfig /flushdns.')
        return $out.ToArray()
    }
    if ($Dns.Count -gt 0 -and $dnsOk.Count -lt $Dns.Count) {
        $failed = ($Dns | Where-Object { -not $_.Resolved } | ForEach-Object Name) -join ', '
        $out.Add("Some names do not resolve ($failed): check spelling, split-DNS/VPN for internal names, or the record itself.")
    }
    if ($Tcp.Count -gt 0 -and $tcpOk.Count -eq 0) {
        if (@($Proxy).Count -gt 0) {
            $out.Add("DNS works but no TCP connection succeeds and a proxy is configured ($((@($Proxy) | ForEach-Object Source) -join ', ')). Check the proxy is reachable and the user's browser/app uses the same setting.")
        }
        else {
            $out.Add('DNS works but no TCP connection succeeds and no proxy is set: outbound traffic is blocked (firewall, captive portal on hotel/guest Wi-Fi) or the service is down.')
        }
    }
    elseif ($Tcp.Count -gt 0 -and $tcpOk.Count -lt $Tcp.Count) {
        $failed = ($Tcp | Where-Object { -not $_.Open } | ForEach-Object { "$($_.ComputerName):$($_.Port)" }) -join ', '
        $out.Add("Only some endpoints fail ($failed): likely specific to that service. Check its status page (for Microsoft 365: Service health in the admin centre) before troubleshooting the device.")
    }
    if ($out.Count -eq 0 -or ($out.Count -eq 1 -and -not $gatewayAnswers)) {
        $out.Add('Network path looks healthy. The problem is more likely the application, the account (sign-in, licence, MFA) or the remote service.')
    }
    return $out.ToArray()
}
