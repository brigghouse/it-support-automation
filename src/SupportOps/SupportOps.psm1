#Requires -Version 7.2
Set-StrictMode -Version Latest

$script:ModuleRoot = $PSScriptRoot
$script:DefaultDepartmentMap = Join-Path -Path $PSScriptRoot -ChildPath 'Config/department-map.json'

# Audit trail location. Override per call with -AuditLogPath or for the whole
# session with $env:SUPPORTOPS_AUDIT_PATH.
$script:DefaultAuditLogPath = if ($env:SUPPORTOPS_AUDIT_PATH) {
    $env:SUPPORTOPS_AUDIT_PATH
}
else {
    Join-Path -Path ([System.Environment]::GetFolderPath('LocalApplicationData')) -ChildPath 'SupportOps/audit.jsonl'
}

foreach ($folder in @('Private', 'Public')) {
    $files = Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath $folder) -Filter '*.ps1' -ErrorAction SilentlyContinue
    foreach ($file in $files) {
        . $file.FullName
    }
}
