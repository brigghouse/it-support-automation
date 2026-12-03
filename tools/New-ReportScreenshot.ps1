<#
.SYNOPSIS
    Rebuilds docs/images/device-health-report.html from the unhealthy fixture.
    The README screenshot is taken from that page with tools/screenshot.js.
#>
[CmdletBinding()]
param()
$root = Split-Path -Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'src/SupportOps/SupportOps.psd1') -Force
$out = Join-Path $root 'docs/images/device-health-report.html'
Get-SODeviceHealth -RawDataPath (Join-Path $root 'tests/fixtures/device-raw-unhealthy.json') -AsOf '2026-11-20T09:00:00Z' |
    Export-SODeviceHealthReport -Path $out -TicketId 'INC-20417' | Select-Object -ExpandProperty FullName
