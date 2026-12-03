<#
.SYNOPSIS
    Runs PSScriptAnalyzer on the module, tests and tools. Fails on any finding.
.DESCRIPTION
    Suppressions are only allowed in code, with SuppressMessageAttribute and a
    Justification, so every exception is visible next to the code it excuses.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
$settings = Join-Path $root 'PSScriptAnalyzerSettings.psd1'

$findings = foreach ($folder in 'src', 'tests', 'tools') {
    Invoke-ScriptAnalyzer -Path (Join-Path $root $folder) -Recurse -Settings $settings
}
$findings = @($findings)
$suppressed = foreach ($folder in 'src', 'tests', 'tools') {
    Invoke-ScriptAnalyzer -Path (Join-Path $root $folder) -Recurse -Settings $settings -SuppressedOnly
}
$suppressed = @($suppressed)

$version = (Get-Module PSScriptAnalyzer).Version.ToString()
Write-Output "PSScriptAnalyzer ${version}: $($findings.Count) finding(s), $($suppressed.Count) suppressed finding(s), all covered by a SuppressMessageAttribute with a written justification."
$findings | Format-Table -AutoSize RuleName, Severity, ScriptName, Line, Message | Out-String -Width 220 | Write-Output
$suppressed | Group-Object RuleName | ForEach-Object { "  suppressed: $($_.Name) x$($_.Count)" } | Write-Output

if ($env:GITHUB_STEP_SUMMARY) {
    $lines = @(
        '### PSScriptAnalyzer'
        ''
        "Version ${version}: **$($findings.Count)** finding(s), $($suppressed.Count) suppressed finding(s), all covered by a SuppressMessageAttribute with a written justification."
        ''
    )
    if ($findings.Count -gt 0) {
        $lines += '| Rule | Severity | File | Line |'
        $lines += '| --- | --- | --- | --- |'
        $lines += $findings | ForEach-Object { "| $($_.RuleName) | $($_.Severity) | $($_.ScriptName) | $($_.Line) |" }
    }
    $lines | Add-Content -Path $env:GITHUB_STEP_SUMMARY
}

if ($findings.Count -gt 0) { exit 1 }
