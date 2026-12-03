function Assert-SOCommand {
    <#
    .SYNOPSIS
        Throws a clear, actionable error when a required cmdlet is not available.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]] $Name,

        [Parameter(Mandatory)]
        [string] $Module
    )

    $missing = @($Name | Where-Object { -not (Get-Command -Name $_ -ErrorAction SilentlyContinue) })
    if ($missing.Count -gt 0) {
        throw "Missing command(s): $($missing -join ', '). Install-Module $Module (or import it) and connect before running this function."
    }
}

function New-SOStepResult {
    <#
    .SYNOPSIS
        One line of the step log every JML/AD function returns.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds an in-memory object; changes no system state.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [string] $Step,
        [Parameter(Mandatory)] [AllowEmptyString()] [string] $Target,
        [Parameter(Mandatory)] [ValidateSet('Done', 'Skipped', 'WhatIf', 'Failed')] [string] $Status,
        [string] $Detail = ''
    )

    [pscustomobject]@{
        PSTypeName = 'SupportOps.Step'
        Step       = $Step
        Target     = $Target
        Status     = $Status
        Detail     = $Detail
    }
}

function Get-SOOverallStatus {
    <#
    .SYNOPSIS
        Summarises a list of steps: Failed beats WhatIf beats Done.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Steps
    )

    $failed = @($Steps | Where-Object Status -EQ 'Failed').Count
    $done = @($Steps | Where-Object Status -EQ 'Done').Count
    if ($failed -gt 0 -and $done -gt 0) { return 'Partial' }
    if ($failed -gt 0) { return 'Failed' }
    if (@($Steps | Where-Object Status -EQ 'WhatIf').Count -gt 0) { return 'WhatIf' }
    return 'Completed'
}

function Write-SOAuditLog {
    <#
    .SYNOPSIS
        Appends one JSON line per action to the audit trail.
    .DESCRIPTION
        The audit trail records who did what, to whom, under which ticket and
        with what result. It refuses any detail key that looks like a secret,
        so a careless caller cannot write a password to disk by accident.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $Action,
        [Parameter(Mandatory)] [string] $Target,
        [Parameter(Mandatory)] [string] $TicketId,
        [Parameter(Mandatory)] [string] $Result,
        [hashtable] $Detail = @{},
        [string] $Path = $script:DefaultAuditLogPath
    )

    foreach ($key in $Detail.Keys) {
        if ($key -match '(?i)password|secret|token|credential') {
            throw "Refusing to write key '$key' to the audit log."
        }
        if ($Detail[$key] -is [securestring]) {
            throw "Refusing to write a SecureString ('$key') to the audit log."
        }
    }

    $operator = if ($env:USERNAME) { $env:USERNAME } elseif ($env:USER) { $env:USER } else { 'unknown' }
    $entry = [ordered]@{
        timestampUtc = [DateTime]::UtcNow.ToString('o')
        operator     = $operator
        host         = [System.Environment]::MachineName
        ticket       = $TicketId
        action       = $Action
        target       = $Target
        result       = $Result
        detail       = $Detail
    }

    $directory = Split-Path -Path $Path -Parent
    if ($directory -and -not (Test-Path -LiteralPath $directory)) {
        $null = New-Item -ItemType Directory -Path $directory -Force -WhatIf:$false -Confirm:$false
    }
    $line = $entry | ConvertTo-Json -Depth 5 -Compress
    Add-Content -LiteralPath $Path -Value $line -Encoding utf8 -WhatIf:$false -Confirm:$false
}

function Get-SODepartmentMap {
    <#
    .SYNOPSIS
        Loads and validates the department -> groups/licences map.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [string] $Path = $script:DefaultDepartmentMap
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Department map not found: $Path"
    }
    $map = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -AsHashtable
    if (-not $map.ContainsKey('_AllStaff')) {
        throw "Department map '$Path' has no _AllStaff entry."
    }
    foreach ($key in @($map.Keys)) {
        if ($key -eq '$comment') { $map.Remove($key); continue }
        foreach ($field in 'Groups', 'Licences') {
            if (-not $map[$key].ContainsKey($field)) { $map[$key][$field] = @() }
            $map[$key][$field] = @($map[$key][$field])
        }
    }
    return $map
}

function Get-SODepartmentEntitlement {
    <#
    .SYNOPSIS
        Groups and licences a department gets (department-specific only, or including _AllStaff).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [hashtable] $Map,
        [Parameter(Mandatory)] [string] $Department,
        [switch] $IncludeAllStaff
    )

    $entry = $Map.Keys | Where-Object { $_ -eq $Department } | Select-Object -First 1
    if (-not $entry -or $entry -eq '_AllStaff') {
        $known = ($Map.Keys | Where-Object { $_ -ne '_AllStaff' } | Sort-Object) -join ', '
        throw "Unknown department '$Department'. Known departments: $known"
    }

    $groups = [System.Collections.Generic.List[string]]::new()
    $licences = [System.Collections.Generic.List[string]]::new()
    if ($IncludeAllStaff) {
        $Map['_AllStaff'].Groups | ForEach-Object { $groups.Add($_) }
        $Map['_AllStaff'].Licences | ForEach-Object { $licences.Add($_) }
    }
    $Map[$entry].Groups | ForEach-Object { if (-not $groups.Contains($_)) { $groups.Add($_) } }
    $Map[$entry].Licences | ForEach-Object { if (-not $licences.Contains($_)) { $licences.Add($_) } }

    [pscustomobject]@{
        Department = $entry
        Groups     = $groups.ToArray()
        Licences   = $licences.ToArray()
    }
}

function ConvertTo-SOAsciiName {
    <#
    .SYNOPSIS
        Lower-case, ASCII-only form of a name for use in a UPN or mail nickname.
    .EXAMPLE
        ConvertTo-SOAsciiName 'Núñez-García'   # returns 'nunez-garcia'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string] $Name
    )

    $decomposed = $Name.Normalize([System.Text.NormalizationForm]::FormD)
    $builder = [System.Text.StringBuilder]::new()
    foreach ($char in $decomposed.ToCharArray()) {
        if ([System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($char) -ne [System.Globalization.UnicodeCategory]::NonSpacingMark) {
            $null = $builder.Append($char)
        }
    }
    $ascii = $builder.ToString().ToLowerInvariant()
    # Keep letters, digits and hyphens; drop spaces, apostrophes and anything else.
    return ($ascii -replace "[^a-z0-9\-]", '')
}
