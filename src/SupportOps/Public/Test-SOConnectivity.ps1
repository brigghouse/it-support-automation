function Test-SOConnectivity {
    <#
    .SYNOPSIS
        Layered network check: gateway, DNS, TCP ports, proxy and (optionally)
        traceroute, ending in a plain-English diagnosis.

    .DESCRIPTION
        Works from the bottom up the way a first-line engineer would on a
        "the internet isn't working" call:

          1. Is there a default gateway, and does it answer?
          2. Do the target names resolve?
          3. Can we open a TCP connection to each target/port?
          4. Is a proxy configured (environment, WinINET, PAC, WinHTTP)?
          5. Optional traceroute to the first target, summarised.

        Runs on Windows, Linux and macOS (proxy sources other than environment
        variables are Windows-only).

    .EXAMPLE
        Test-SOConnectivity

        Checks Microsoft 365 sign-in and Exchange Online on port 443.

    .EXAMPLE
        Test-SOConnectivity -Target vpn.contoso.co.uk, intranet.contoso.local -Port 443, 3389 -IncludeTraceRoute |
            Select-Object -ExpandProperty Diagnosis
    #>
    [CmdletBinding()]
    [OutputType('SupportOps.ConnectivityResult')]
    param(
        [string[]] $Target = @('login.microsoftonline.com', 'outlook.office365.com'),

        [ValidateRange(1, 65535)]
        [int[]] $Port = @(443),

        [ValidateRange(1, 10)]
        [int] $PingCount = 4,

        [ValidateRange(100, 30000)]
        [int] $TcpTimeoutMs = 3000,

        [switch] $IncludeTraceRoute,

        [ValidateRange(1, 64)]
        [int] $MaxHops = 20
    )

    $checks = [System.Collections.Generic.List[object]]::new()

    # 1. Gateway
    $gateway = Get-SODefaultGateway
    $gatewayPing = $null
    if ($gateway) {
        $gatewayPing = Test-SOPing -Target $gateway -Count $PingCount
        $status = if ($gatewayPing.Received -gt 0) { 'Pass' } else { 'Warn' }
        $checks.Add([pscustomobject]@{ Layer = 'Gateway'; Target = $gateway; Status = $status; Detail = "$($gatewayPing.Received)/$($gatewayPing.Sent) replies, avg $($gatewayPing.AverageMs) ms" })
    }
    else {
        $checks.Add([pscustomobject]@{ Layer = 'Gateway'; Target = ''; Status = 'Fail'; Detail = 'No default gateway' })
    }

    # 2. DNS
    $dns = foreach ($name in $Target) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $addresses = @(Resolve-SODnsName -Name $name)
            $sw.Stop()
            [pscustomobject]@{ Name = $name; Resolved = $addresses.Count -gt 0; Addresses = $addresses; ElapsedMs = $sw.ElapsedMilliseconds; Error = '' }
        }
        catch {
            $sw.Stop()
            [pscustomobject]@{ Name = $name; Resolved = $false; Addresses = @(); ElapsedMs = $sw.ElapsedMilliseconds; Error = $_.Exception.GetBaseException().Message }
        }
    }
    $dns = @($dns)
    foreach ($d in $dns) {
        $checks.Add([pscustomobject]@{
                Layer = 'DNS'; Target = $d.Name; Status = $(if ($d.Resolved) { 'Pass' } else { 'Fail' })
                Detail = $(if ($d.Resolved) { "$($d.Addresses -join ', ') in $($d.ElapsedMs) ms" } else { $d.Error })
            })
    }

    # 3. TCP
    $tcp = @(foreach ($d in $dns) {
            if (-not $d.Resolved) { continue }
            foreach ($p in $Port) { Test-SOTcpPort -ComputerName $d.Name -Port $p -TimeoutMs $TcpTimeoutMs }
        })
    foreach ($t in $tcp) {
        $checks.Add([pscustomobject]@{
                Layer = 'TCP'; Target = "$($t.ComputerName):$($t.Port)"; Status = $(if ($t.Open) { 'Pass' } else { 'Fail' })
                Detail = $(if ($t.Open) { "Connected in $($t.ElapsedMs) ms" } else { $t.Error })
            })
    }

    # 4. Proxy
    $proxy = @(Get-SOProxySetting)
    if ($proxy.Count -gt 0) {
        foreach ($px in $proxy) { $checks.Add([pscustomobject]@{ Layer = 'Proxy'; Target = $px.Source; Status = 'Info'; Detail = "$($px.Proxy)" }) }
    }
    else {
        $checks.Add([pscustomobject]@{ Layer = 'Proxy'; Target = ''; Status = 'Info'; Detail = 'No proxy configured (direct connection)' })
    }

    # 5. Traceroute
    $trace = $null
    if ($IncludeTraceRoute -and $Target.Count -gt 0) {
        try {
            $hops = @(Invoke-SOTraceRoute -Target $Target[0] -MaxHops $MaxHops)
            $first = $dns | Where-Object Name -EQ $Target[0] | Select-Object -First 1
            $trace = Get-SOTraceRouteSummary -Hops $hops -TargetAddress @($first.Addresses)
            $checks.Add([pscustomobject]@{ Layer = 'Route'; Target = $Target[0]; Status = $(if ($trace.ReachedTarget) { 'Pass' } else { 'Warn' }); Detail = $trace.Text })
        }
        catch {
            $checks.Add([pscustomobject]@{ Layer = 'Route'; Target = $Target[0]; Status = 'Info'; Detail = $_.Exception.Message })
        }
    }

    $diagnosis = @(Get-SOConnectivityDiagnosis -Gateway $gateway -GatewayPing $gatewayPing -Dns $dns -Tcp $tcp -Proxy $proxy)
    $overall = if (@($checks | Where-Object Status -EQ 'Fail').Count -gt 0) { 'Fail' } elseif (@($checks | Where-Object Status -EQ 'Warn').Count -gt 0) { 'Warn' } else { 'Pass' }

    [pscustomobject]@{
        PSTypeName    = 'SupportOps.ConnectivityResult'
        ComputerName  = [System.Environment]::MachineName
        TestedUtc     = [datetime]::UtcNow
        OverallStatus = $overall
        Diagnosis     = $diagnosis
        Checks        = $checks.ToArray()
        TraceRoute    = $trace
    }
}
