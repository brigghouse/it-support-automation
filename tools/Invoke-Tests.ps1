<#
.SYNOPSIS
    Runs the Pester suite with code coverage. Used locally and in CI.
.EXAMPLE
    ./tools/Invoke-Tests.ps1
.EXAMPLE
    ./tools/Invoke-Tests.ps1 -CI   # writes test-results/ and fails the process on any failure
#>
[CmdletBinding()]
param(
    [switch] $CI,
    [ValidateRange(0, 100)]
    [int] $MinimumCoverage = 75
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
Import-Module Pester -MinimumVersion 5.5.0 -MaximumVersion 5.99.99

$out = Join-Path $root 'test-results'
$null = New-Item -ItemType Directory -Path $out -Force

$config = New-PesterConfiguration
$config.Run.Path = Join-Path $root 'tests'
$config.Run.PassThru = $true
$config.Output.Verbosity = if ($CI) { 'Normal' } else { 'Detailed' }
$config.TestResult.Enabled = $true
$config.TestResult.OutputFormat = 'NUnitXml'
$config.TestResult.OutputPath = Join-Path $out 'pester.xml'
$config.CodeCoverage.Enabled = $true
$config.CodeCoverage.Path = Join-Path $root 'src/SupportOps'
$config.CodeCoverage.OutputFormat = 'JaCoCo'
$config.CodeCoverage.OutputPath = Join-Path $out 'coverage.xml'
$config.CodeCoverage.CoveragePercentTarget = $MinimumCoverage

$result = Invoke-Pester -Configuration $config

$coverage = if ($result.CodeCoverage) { [math]::Round($result.CodeCoverage.CoveragePercent, 1) } else { 0 }
$summary = [pscustomobject]@{
    Os          = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
    PowerShell  = $PSVersionTable.PSVersion.ToString()
    Pester      = (Get-Module Pester).Version.ToString()
    Passed      = $result.PassedCount
    Failed      = $result.FailedCount
    Skipped     = $result.SkippedCount
    CoveragePct = $coverage
}
$summary | ConvertTo-Json | Set-Content -Path (Join-Path $out 'summary.json')

if ($env:GITHUB_STEP_SUMMARY) {
    @(
        "### Pester on $($summary.Os)"
        ''
        '| PowerShell | Pester | Passed | Failed | Skipped | Line coverage |'
        '|---|---|---|---|---|---|'
        "| $($summary.PowerShell) | $($summary.Pester) | $($summary.Passed) | $($summary.Failed) | $($summary.Skipped) | $coverage % |"
        ''
    ) | Add-Content -Path $env:GITHUB_STEP_SUMMARY
}

Write-Output $summary

if ($CI) {
    if ($result.FailedCount -gt 0 -or $result.Result -ne 'Passed') { exit 1 }
    if ($coverage -lt $MinimumCoverage) {
        Write-Error "Line coverage $coverage % is below the $MinimumCoverage % target."
        exit 1
    }
}
