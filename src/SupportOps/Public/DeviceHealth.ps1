function ConvertTo-SODeviceHealth {
    <#
    .SYNOPSIS
        Turns raw device data into Pass/Warn/Fail checks with advice for the engineer.

    .DESCRIPTION
        Input has the shape produced by the private collector (and by the JSON
        fixtures in tests/fixtures). Thresholds are parameters so a team can
        match its own standards.

    .EXAMPLE
        Get-Content ./tests/fixtures/device-raw-unhealthy.json -Raw | ConvertFrom-Json |
            ConvertTo-SODeviceHealth -AsOf '2026-11-20T09:00:00Z'
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingPositionalParameters', '', Justification = 'Add-Check is a local four-argument helper; positional calls keep the table of checks readable.')]
    [CmdletBinding()]
    [OutputType('SupportOps.DeviceHealth')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [object] $RawData,

        [ValidateRange(1, 99)] [int] $DiskWarnPercent = 20,
        [ValidateRange(1, 99)] [int] $DiskFailPercent = 10,
        [ValidateRange(1, 365)] [int] $UptimeWarnDays = 14,
        [ValidateRange(1, 365)] [int] $SignatureWarnDays = 3,
        [ValidateRange(1, 365)] [int] $SignatureFailDays = 7,
        [ValidateRange(1, 365)] [int] $UpdateWarnDays = 35,
        [ValidateRange(1, 365)] [int] $UpdateFailDays = 60,

        [datetime] $AsOf = [datetime]::UtcNow
    )

    process {
        $now = $AsOf.ToUniversalTime()
        $checks = [System.Collections.Generic.List[object]]::new()
        function Add-Check([string]$Area, [string]$Check, [string]$Status, [string]$Value, [string]$Advice = '') {
            $checks.Add([pscustomobject]@{ Area = $Area; Check = $Check; Status = $Status; Value = $Value; Advice = $Advice })
        }

        $onWindows = $RawData.Platform -eq 'Windows'

        # --- Disk ---
        $disks = foreach ($d in @($RawData.Disks)) {
            if ($null -eq $d -or [int64]$d.Size -le 0) { continue }
            $freePct = [math]::Round(([int64]$d.FreeSpace / [int64]$d.Size) * 100, 1)
            $freeGb = [math]::Round([int64]$d.FreeSpace / 1GB, 1)
            $sizeGb = [math]::Round([int64]$d.Size / 1GB, 1)
            $status = if ($freePct -lt $DiskFailPercent) { 'Fail' } elseif ($freePct -lt $DiskWarnPercent) { 'Warn' } else { 'Pass' }
            $advice = switch ($status) {
                'Fail' { 'Very low space: run Disk Clean-up / Storage Sense, clear Downloads and temp, check OneDrive Files On-Demand.' }
                'Warn' { 'Low space: free some space before the next feature update (needs ~20 GB).' }
                default { '' }
            }
            Add-Check 'Storage' "Free space $($d.DeviceID)" $status "$freeGb GB free of $sizeGb GB ($freePct%)" $advice
            [pscustomobject]@{ Drive = $d.DeviceID; SizeGB = $sizeGb; FreeGB = $freeGb; FreePercent = $freePct; Status = $status }
        }
        if (@($disks).Count -eq 0) { Add-Check 'Storage' 'Free space' 'Unknown' 'No disk data' }

        # --- Uptime ---
        $uptimeDays = $null
        $boot = if ($RawData.OperatingSystem) { ConvertTo-SODateTime $RawData.OperatingSystem.LastBootUpTime } else { $null }
        if ($boot) {
            $uptimeDays = [math]::Round(($now - $boot).TotalDays, 1)
            $status = if ($uptimeDays -gt $UptimeWarnDays) { 'Warn' } else { 'Pass' }
            Add-Check 'System' 'Uptime' $status "$uptimeDays days (last boot $($boot.ToString('yyyy-MM-dd HH:mm')) UTC)" $(if ($status -eq 'Warn') { 'Ask the user to restart (Start > Power > Restart, not Shut down - Fast Startup keeps the session).' })
        }
        else { Add-Check 'System' 'Uptime' 'Unknown' 'Boot time not available' }

        # --- Pending reboot ---
        if ($onWindows -and $RawData.PendingReboot) {
            $reasons = @()
            if ($RawData.PendingReboot.ComponentBasedServicing) { $reasons += 'Component Based Servicing' }
            if ($RawData.PendingReboot.WindowsUpdate) { $reasons += 'Windows Update' }
            if ($RawData.PendingReboot.PendingFileRename) { $reasons += 'Pending file rename' }
            if ($reasons.Count -gt 0) { Add-Check 'System' 'Pending reboot' 'Warn' ($reasons -join ', ') 'Restart to finish installing updates.' }
            else { Add-Check 'System' 'Pending reboot' 'Pass' 'None' }
        }
        elseif (-not $onWindows) { Add-Check 'System' 'Pending reboot' 'NotApplicable' "Not checked on $($RawData.Platform)" }
        else { Add-Check 'System' 'Pending reboot' 'Unknown' 'Not collected' }

        # --- Windows Update ---
        if ($onWindows -and $RawData.WindowsUpdate) {
            $lastUpdate = ConvertTo-SODateTime $RawData.WindowsUpdate.LastInstalledUtc
            if ($lastUpdate) {
                $age = [int][math]::Floor(($now - $lastUpdate).TotalDays)
                $status = if ($age -gt $UpdateFailDays) { 'Fail' } elseif ($age -gt $UpdateWarnDays) { 'Warn' } else { 'Pass' }
                $value = "$($RawData.WindowsUpdate.LastInstalledKb) installed $age days ago"
                if ($null -ne $RawData.WindowsUpdate.PendingCount) { $value += "; $($RawData.WindowsUpdate.PendingCount) pending" }
                Add-Check 'Security' 'Windows Update' $status $value $(if ($status -ne 'Pass') { 'Check Settings > Windows Update for errors; check the device in Intune > Windows updates reports.' })
            }
            else { Add-Check 'Security' 'Windows Update' 'Unknown' 'No installed update date found' }
        }
        elseif (-not $onWindows) { Add-Check 'Security' 'Windows Update' 'NotApplicable' "Use the OS updater on $($RawData.Platform)" }
        else { Add-Check 'Security' 'Windows Update' 'Unknown' 'Not collected' }

        # --- BitLocker ---
        if ($onWindows -and $null -ne $RawData.BitLocker) {
            $osVolume = @($RawData.BitLocker) | Where-Object { $_.VolumeType -eq 'OperatingSystem' } | Select-Object -First 1
            if (-not $osVolume) { $osVolume = @($RawData.BitLocker) | Where-Object { $_.MountPoint -eq 'C:' } | Select-Object -First 1 }
            if ($osVolume) {
                $on = $osVolume.ProtectionStatus -eq 'On'
                $status = if ($on) { 'Pass' } else { 'Fail' }
                Add-Check 'Security' "BitLocker $($osVolume.MountPoint)" $status "$($osVolume.ProtectionStatus) / $($osVolume.VolumeStatus) ($($osVolume.EncryptionPercentage)%)" $(if (-not $on) { 'OS drive not protected. If suspended after a BIOS update, resume protection; otherwise check the Intune BitLocker policy and escalate to second line.' })
            }
            else { Add-Check 'Security' 'BitLocker' 'Unknown' 'No OS volume in data' }
        }
        elseif (-not $onWindows) { Add-Check 'Security' 'Disk encryption' 'NotApplicable' 'Check FileVault/LUKS separately' }
        else { Add-Check 'Security' 'BitLocker' 'Unknown' 'Run elevated to read BitLocker status' }

        # --- Defender ---
        if ($onWindows -and $RawData.Defender) {
            $def = $RawData.Defender
            $avOn = [bool]$def.AntivirusEnabled -and [bool]$def.AMServiceEnabled
            Add-Check 'Security' 'Defender antivirus' $(if ($avOn) { 'Pass' } else { 'Fail' }) $(if ($avOn) { 'Enabled' } else { 'Disabled' }) $(if (-not $avOn) { 'Antivirus off: treat as a security incident until explained. Escalate.' })
            $rtp = [bool]$def.RealTimeProtectionEnabled
            Add-Check 'Security' 'Real-time protection' $(if ($rtp) { 'Pass' } else { 'Fail' }) $(if ($rtp) { 'On' } else { 'Off' }) $(if (-not $rtp) { 'Real-time protection off. Check for tamper protection and third-party AV. Escalate to security.' })
            $sigDate = ConvertTo-SODateTime $def.AntivirusSignatureLastUpdated
            if ($sigDate) {
                $sigAge = [math]::Round(($now - $sigDate).TotalDays, 1)
                $status = if ($sigAge -gt $SignatureFailDays) { 'Fail' } elseif ($sigAge -gt $SignatureWarnDays) { 'Warn' } else { 'Pass' }
                Add-Check 'Security' 'Defender signatures' $status "$sigAge days old" $(if ($status -ne 'Pass') { 'Run Update-MpSignature; if it fails check proxy/WSUS settings.' })
            }
        }
        elseif (-not $onWindows) { Add-Check 'Security' 'Antivirus' 'NotApplicable' "Not checked on $($RawData.Platform)" }
        else { Add-Check 'Security' 'Defender' 'Unknown' 'Not collected' }

        # --- Network ---
        $nics = @($RawData.Network | Where-Object { $_ })
        $active = @($nics | Where-Object { $_.Status -eq 'Up' -and @($_.IPv4DefaultGateway).Count -gt 0 })
        $apipa = @($nics | Where-Object { @($_.IPv4Address) -match '^169\.254\.' })
        if ($apipa.Count -gt 0 -and $active.Count -eq 0) {
            Add-Check 'Network' 'IP address' 'Fail' "$($apipa[0].InterfaceAlias): $(@($apipa[0].IPv4Address) -join ', ')" 'Self-assigned 169.254.x.x address: DHCP failed. Check cable/Wi-Fi, then ipconfig /release and /renew.'
        }
        elseif ($active.Count -gt 0) {
            $nic = $active[0]
            Add-Check 'Network' 'IP address' 'Pass' "$($nic.InterfaceAlias): $(@($nic.IPv4Address) -join ', ') via $(@($nic.IPv4DefaultGateway) -join ', ')"
            if (@($nic.DNSServer).Count -eq 0) { Add-Check 'Network' 'DNS servers' 'Warn' 'None configured' 'No DNS servers: names will not resolve. Check DHCP options or VPN client.' }
            else { Add-Check 'Network' 'DNS servers' 'Pass' (@($nic.DNSServer) -join ', ') }
        }
        else { Add-Check 'Network' 'IP address' 'Fail' 'No interface with a default gateway' 'Not connected. Check Wi-Fi/cable and airplane mode.' }

        # --- Processes ---
        $top = @($RawData.Processes | Where-Object { $_ } | ForEach-Object {
                [pscustomobject]@{ Name = $_.Name; Id = $_.Id; CpuSeconds = $_.CPU; MemoryMB = [math]::Round([int64]$_.WorkingSet64 / 1MB, 0) }
            } | Sort-Object -Property CpuSeconds -Descending)

        $order = @{ Fail = 3; Warn = 2; Unknown = 1; Pass = 0; NotApplicable = 0 }
        $worst = ($checks | Sort-Object -Property { $order[$_.Status] } -Descending | Select-Object -First 1).Status
        $overall = if ($worst -in 'Pass', 'NotApplicable', 'Unknown') { if (@($checks | Where-Object Status -EQ 'Unknown').Count -gt 0) { 'Warn' } else { 'Pass' } } else { $worst }

        [pscustomobject]@{
            PSTypeName      = 'SupportOps.DeviceHealth'
            ComputerName    = $RawData.ComputerName
            Platform        = $RawData.Platform
            OperatingSystem = if ($RawData.OperatingSystem) { "$($RawData.OperatingSystem.Caption) $($RawData.OperatingSystem.Version)".Trim() } else { $null }
            CollectedUtc    = ConvertTo-SODateTime $RawData.CollectedUtc
            OverallStatus   = $overall
            UptimeDays      = $uptimeDays
            Checks          = $checks.ToArray()
            Disks           = @($disks)
            TopProcesses    = $top
            Network         = $nics
            CollectionNotes = @($RawData.CollectionNotes)
        }
    }
}

function Get-SODeviceHealth {
    <#
    .SYNOPSIS
        First-line triage of a device: disk, uptime, pending reboot, Windows
        Update, BitLocker, Defender, top processes and network config.

    .DESCRIPTION
        Runs on the user's device (for example through a remote session or the
        Intune "Run remediation" / RMM script feature) and returns one object
        with Pass/Warn/Fail checks. On Linux and macOS the Windows-only checks
        are reported as NotApplicable rather than failing.

        -RawDataPath interprets a saved collection instead of the local machine;
        this is how the tests and the README screenshot are produced.

    .EXAMPLE
        Get-SODeviceHealth | Export-SODeviceHealthReport -Path "$env:PUBLIC\health.html"

    .EXAMPLE
        Get-SODeviceHealth -RawDataPath ./tests/fixtures/device-raw-unhealthy.json -AsOf '2026-11-20T09:00:00Z'
    #>
    [CmdletBinding()]
    [OutputType('SupportOps.DeviceHealth')]
    param(
        [string] $RawDataPath,

        [ValidateRange(1, 50)]
        [int] $TopProcessCount = 8,

        # Windows only, slow: asks the Windows Update agent how many updates are pending.
        [switch] $IncludePendingUpdates,

        [datetime] $AsOf = [datetime]::UtcNow,

        # Save the raw collection too (useful to attach to a ticket for second line).
        [string] $SaveRawDataPath
    )

    $raw = if ($RawDataPath) {
        Get-Content -LiteralPath $RawDataPath -Raw | ConvertFrom-Json
    }
    else {
        Get-SORawDeviceData -TopProcessCount $TopProcessCount -IncludePendingUpdates:$IncludePendingUpdates
    }

    if ($SaveRawDataPath) {
        $raw | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $SaveRawDataPath -Encoding utf8
    }

    ConvertTo-SODeviceHealth -RawData $raw -AsOf $AsOf
}

function Export-SODeviceHealthReport {
    <#
    .SYNOPSIS
        Writes a device health result to a self-contained HTML page or to JSON.

    .EXAMPLE
        Get-SODeviceHealth | Export-SODeviceHealthReport -Path ./health.html
    .EXAMPLE
        Get-SODeviceHealth | Export-SODeviceHealthReport -Path ./health.json -Format Json
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [PSTypeName('SupportOps.DeviceHealth')]
        [object] $InputObject,

        [Parameter(Mandatory)]
        [string] $Path,

        [ValidateSet('Html', 'Json')]
        [string] $Format,

        [string] $TicketId
    )

    process {
        if (-not $Format) {
            $Format = if ([System.IO.Path]::GetExtension($Path) -eq '.json') { 'Json' } else { 'Html' }
        }

        if ($Format -eq 'Json') {
            $InputObject | Select-Object -Property * | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Path -Encoding utf8
            return Get-Item -LiteralPath $Path
        }

        $h = $InputObject
        $e = { param($v) ConvertTo-SOHtmlEncoded $v }
        $counts = @{}
        foreach ($s in 'Pass', 'Warn', 'Fail') { $counts[$s] = @($h.Checks | Where-Object Status -EQ $s).Count }

        $sb = [System.Text.StringBuilder]::new()
        $null = $sb.AppendLine('<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
        $null = $sb.AppendLine("<title>Device health - $(& $e $h.ComputerName)</title><style>$(Get-SOReportCss)</style></head><body><main>")
        $null = $sb.AppendLine('<header><div>')
        $null = $sb.AppendLine("<h1>Device health: $(& $e $h.ComputerName)</h1>")
        $ticketText = if ($TicketId) { " &middot; Ticket $(& $e $TicketId)" } else { '' }
        $null = $sb.AppendLine("<div class=`"meta`">$(& $e $h.OperatingSystem) &middot; collected $(& $e $h.CollectedUtc)$ticketText</div>")
        $null = $sb.AppendLine("</div><span class=`"badge overall $(& $e $h.OverallStatus)`">Overall: $(& $e $h.OverallStatus)</span></header>")

        $null = $sb.AppendLine('<section class="grid">')
        $null = $sb.AppendLine("<div class=`"kpi`"><b>$($counts.Fail)</b><span>checks failing</span></div>")
        $null = $sb.AppendLine("<div class=`"kpi`"><b>$($counts.Warn)</b><span>warnings</span></div>")
        $null = $sb.AppendLine("<div class=`"kpi`"><b>$($counts.Pass)</b><span>checks passing</span></div>")
        $uptimeText = if ($null -ne $h.UptimeDays) { "$($h.UptimeDays) d" } else { 'n/a' }
        $null = $sb.AppendLine("<div class=`"kpi`"><b>$(& $e $uptimeText)</b><span>uptime</span></div>")
        $null = $sb.AppendLine('</section>')

        $null = $sb.AppendLine('<section class="card"><h2>Checks</h2><table><tr><th>Status</th><th>Area</th><th>Check</th><th>Value</th><th>What to do</th></tr>')
        $order = @{ Fail = 0; Warn = 1; Unknown = 2; Pass = 3; NotApplicable = 4 }
        foreach ($c in ($h.Checks | Sort-Object -Property { $order[$_.Status] }, Area)) {
            $null = $sb.AppendLine("<tr><td><span class=`"badge $(& $e $c.Status)`">$(& $e $c.Status)</span></td><td>$(& $e $c.Area)</td><td>$(& $e $c.Check)</td><td>$(& $e $c.Value)</td><td class=`"advice`">$(& $e $c.Advice)</td></tr>")
        }
        $null = $sb.AppendLine('</table></section>')

        $null = $sb.AppendLine('<section class="card"><h2>Top processes by CPU time</h2><table><tr><th>Process</th><th class="num">PID</th><th class="num">CPU (s)</th><th class="num">Memory (MB)</th></tr>')
        foreach ($p in $h.TopProcesses) {
            $null = $sb.AppendLine("<tr><td>$(& $e $p.Name)</td><td class=`"num`">$(& $e $p.Id)</td><td class=`"num`">$(& $e $p.CpuSeconds)</td><td class=`"num`">$(& $e $p.MemoryMB)</td></tr>")
        }
        $null = $sb.AppendLine('</table></section>')

        $null = $sb.AppendLine('<section class="card"><h2>Network</h2><table><tr><th>Interface</th><th>Status</th><th>IPv4</th><th>Gateway</th><th>DNS</th></tr>')
        foreach ($n in $h.Network) {
            $null = $sb.AppendLine("<tr><td>$(& $e $n.InterfaceAlias)</td><td>$(& $e $n.Status)</td><td>$(& $e $n.IPv4Address)</td><td>$(& $e $n.IPv4DefaultGateway)</td><td>$(& $e $n.DNSServer)</td></tr>")
        }
        $null = $sb.AppendLine('</table></section>')

        if (@($h.CollectionNotes).Count -gt 0) {
            $null = $sb.AppendLine("<footer>Collection notes: $(& $e (@($h.CollectionNotes) -join ' | '))</footer>")
        }
        $null = $sb.AppendLine('<footer>Generated by SupportOps Get-SODeviceHealth. Contains no passwords or personal files; safe to attach to the ticket.</footer>')
        $null = $sb.AppendLine('</main></body></html>')

        Set-Content -LiteralPath $Path -Value $sb.ToString() -Encoding utf8
        Get-Item -LiteralPath $Path
    }
}
