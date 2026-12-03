function Get-SOPlatform {
    [CmdletBinding()]
    [OutputType([string])]
    param()
    if ($IsWindows) { return 'Windows' }
    if ($IsMacOS) { return 'macOS' }
    return 'Linux'
}

function Get-SONetworkSnapshot {
    <#
    .SYNOPSIS
        Interface, address, gateway and DNS data via .NET, so it works on Windows, Linux and macOS.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($nic.NetworkInterfaceType -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Loopback) { continue }
        $props = $nic.GetIPProperties()
        $ipv4 = @($props.UnicastAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' } | ForEach-Object { $_.Address.ToString() })
        if ($ipv4.Count -eq 0) { continue }
        $gateways = @($props.GatewayAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' } | ForEach-Object { $_.Address.ToString() })
        $dns = @()
        try { $dns = @($props.DnsAddresses | ForEach-Object { $_.ToString() }) } catch { $dns = @() }
        [pscustomobject]@{
            InterfaceAlias     = $nic.Name
            Description        = $nic.Description
            Status             = $nic.OperationalStatus.ToString()
            IPv4Address        = $ipv4
            IPv4DefaultGateway = $gateways
            DNSServer          = $dns
        }
    }
}

function Get-SORawDeviceData {
    <#
    .SYNOPSIS
        Collects raw health data from the local machine.
    .DESCRIPTION
        Collection is kept separate from interpretation (ConvertTo-SODeviceHealth)
        so the interpretation can be unit-tested with JSON fixtures that have
        the same shape as this output. Anything that fails or does not apply on
        this platform is $null, and the reason is recorded in CollectionNotes.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [int] $TopProcessCount = 8,
        [switch] $IncludePendingUpdates
    )

    $platform = Get-SOPlatform
    $notes = [System.Collections.Generic.List[string]]::new()
    $raw = [ordered]@{
        CollectedUtc    = [datetime]::UtcNow.ToString('o')
        ComputerName    = [System.Environment]::MachineName
        Platform        = $platform
        OperatingSystem = $null
        Disks           = @()
        PendingReboot   = $null
        WindowsUpdate   = $null
        BitLocker       = $null
        Defender        = $null
        Processes       = @()
        Network         = @()
        CollectionNotes = $notes
    }

    if ($platform -eq 'Windows') {
        try {
            $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
            $raw.OperatingSystem = @{
                Caption        = $os.Caption
                Version        = $os.Version
                BuildNumber    = $os.BuildNumber
                LastBootUpTime = $os.LastBootUpTime.ToUniversalTime().ToString('o')
            }
        }
        catch { $notes.Add("OS: $($_.Exception.Message)") }

        try {
            $raw.Disks = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop |
                    ForEach-Object { @{ DeviceID = $_.DeviceID; Size = [int64]$_.Size; FreeSpace = [int64]$_.FreeSpace; FileSystem = $_.FileSystem } })
        }
        catch { $notes.Add("Disks: $($_.Exception.Message)") }

        $raw.PendingReboot = @{
            ComponentBasedServicing = Test-Path -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
            WindowsUpdate           = Test-Path -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
            PendingFileRename       = [bool](Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue)
        }

        try {
            $last = Get-HotFix -ErrorAction Stop | Where-Object InstalledOn | Sort-Object -Property InstalledOn -Descending | Select-Object -First 1
            $pending = $null
            if ($IncludePendingUpdates) {
                # Slow (often 30-90 s); opt-in only.
                $searcher = (New-Object -ComObject 'Microsoft.Update.Session').CreateUpdateSearcher()
                $pending = $searcher.Search('IsInstalled=0 and IsHidden=0 and Type=''Software''').Updates.Count
            }
            $raw.WindowsUpdate = @{
                LastInstalledUtc = if ($last) { $last.InstalledOn.ToUniversalTime().ToString('o') } else { $null }
                LastInstalledKb  = if ($last) { $last.HotFixID } else { $null }
                PendingCount     = $pending
            }
        }
        catch { $notes.Add("Windows Update: $($_.Exception.Message)") }

        try {
            $raw.BitLocker = @(Get-BitLockerVolume -ErrorAction Stop | ForEach-Object {
                    @{
                        MountPoint           = $_.MountPoint
                        VolumeType           = $_.VolumeType.ToString()
                        ProtectionStatus     = $_.ProtectionStatus.ToString()
                        VolumeStatus         = $_.VolumeStatus.ToString()
                        EncryptionPercentage = $_.EncryptionPercentage
                    }
                })
        }
        catch { $notes.Add('BitLocker: needs an elevated session (Get-BitLockerVolume).') }

        try {
            $mp = Get-MpComputerStatus -ErrorAction Stop
            $raw.Defender = @{
                AMServiceEnabled              = $mp.AMServiceEnabled
                AntivirusEnabled              = $mp.AntivirusEnabled
                RealTimeProtectionEnabled     = $mp.RealTimeProtectionEnabled
                IsTamperProtected             = $mp.IsTamperProtected
                AntivirusSignatureLastUpdated = $mp.AntivirusSignatureLastUpdated.ToUniversalTime().ToString('o')
                QuickScanAge                  = $mp.QuickScanAge
            }
        }
        catch { $notes.Add("Defender: $($_.Exception.Message)") }
    }
    else {
        try {
            $boot = Get-Uptime -Since -ErrorAction Stop
            $raw.OperatingSystem = @{
                Caption        = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
                Version        = [System.Environment]::OSVersion.Version.ToString()
                BuildNumber    = $null
                LastBootUpTime = $boot.ToUniversalTime().ToString('o')
            }
        }
        catch { $notes.Add("OS: $($_.Exception.Message)") }

        $raw.Disks = @(Get-PSDrive -PSProvider FileSystem | Where-Object { $null -ne $_.Free -and ($_.Used + $_.Free) -gt 0 } |
                ForEach-Object { @{ DeviceID = $_.Root; Size = [int64]($_.Used + $_.Free); FreeSpace = [int64]$_.Free; FileSystem = $null } })
        $notes.Add('BitLocker, Defender, Windows Update and pending-reboot checks apply to Windows only.')
    }

    $raw.Processes = @(Get-Process | Where-Object { $null -ne $_.CPU } | Sort-Object -Property CPU -Descending |
            Select-Object -First $TopProcessCount | ForEach-Object {
                @{ Name = $_.ProcessName; Id = $_.Id; CPU = [math]::Round($_.CPU, 1); WorkingSet64 = $_.WorkingSet64 }
            })

    try {
        $raw.Network = @(Get-SONetworkSnapshot)
    }
    catch { $notes.Add("Network: $($_.Exception.Message)") }

    return $raw
}

function ConvertTo-SODateTime {
    [CmdletBinding()]
    [OutputType([datetime])]
    param([AllowNull()] [object] $Value)
    if ($null -eq $Value -or "$Value" -eq '') { return $null }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    return [datetime]::Parse([string]$Value, [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AdjustToUniversal -bor [System.Globalization.DateTimeStyles]::AssumeUniversal)
}
