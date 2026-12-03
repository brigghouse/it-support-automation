function Unlock-SOADAccount {
    <#
    .SYNOPSIS
        Unlocks an on-prem AD account and reports why it may have locked.

    .DESCRIPTION
        Reads LockedOut, BadLogonCount and LastBadPasswordAttempt first, so the
        engineer can tell the user something useful ("your phone tried an old
        password at 08:12") instead of only "it's unlocked". If the account is
        not locked, nothing is changed and the result says what to check next.

    .EXAMPLE
        Unlock-SOADAccount -Identity jsmith -TicketId INC-20311
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'ShouldProcess is called for every change through Invoke-SOStep, which receives this function''s $PSCmdlet.')]
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('SupportOps.AdResult')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('SamAccountName')]
        [string] $Identity,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $TicketId,

        # Point at the PDC emulator to see lockouts before they replicate.
        [string] $Server,

        [string] $AuditLogPath = $script:DefaultAuditLogPath
    )

    begin {
        Assert-SOCommand -Module 'ActiveDirectory (RSAT)' -Name @('Get-ADUser', 'Unlock-ADAccount')
    }

    process {
        $adParams = @{ Identity = $Identity; ErrorAction = 'Stop' }
        if ($Server) { $adParams.Server = $Server }

        $user = Get-ADUser @adParams -Properties 'LockedOut', 'BadLogonCount', 'LastBadPasswordAttempt', 'Enabled', 'PasswordExpired'
        $context = New-SOStepContext -TicketId $TicketId -Subject $user.SamAccountName -AuditLogPath $AuditLogPath
        $notes = [System.Collections.Generic.List[string]]::new()
        if (-not $user.Enabled) { $notes.Add('Account is DISABLED - unlocking will not let the user sign in; check for a leaver ticket.') }
        if ($user.PasswordExpired) { $notes.Add('Password has expired - a reset is also needed.') }

        if (-not $user.LockedOut) {
            $context.Steps.Add((New-SOStepResult -Step 'Unlock account' -Target $user.SamAccountName -Status 'Skipped' `
                        -Detail 'Account is not locked. Check password expiry, MFA and the exact error the user sees.'))
        }
        else {
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Unlock account' -StepTarget $user.SamAccountName `
                -SuccessDetail "BadLogonCount $($user.BadLogonCount); last bad attempt $($user.LastBadPasswordAttempt)" -Action {
                Unlock-ADAccount @adParams
            }
        }

        $stepArray = $context.Steps.ToArray()
        [pscustomobject]@{
            PSTypeName             = 'SupportOps.AdResult'
            Action                 = 'Unlock'
            TicketId               = $TicketId
            SamAccountName         = $user.SamAccountName
            WasLockedOut           = [bool]$user.LockedOut
            BadLogonCount          = $user.BadLogonCount
            LastBadPasswordAttempt = $user.LastBadPasswordAttempt
            Notes                  = $notes.ToArray()
            Status                 = Get-SOOverallStatus -Steps $stepArray
            Steps                  = $stepArray
        }
    }
}

function Reset-SOADPassword {
    <#
    .SYNOPSIS
        Resets an AD password to a random temporary one and forces a change at next logon.

    .DESCRIPTION
        -IdentityVerifiedBy is mandatory on purpose. Service desk password
        resets are a common social-engineering route into a company, so the
        engineer has to record how the caller's identity was checked; the
        method is written to the audit trail.

        The new password is generated with a cryptographic RNG, set with
        Set-ADAccountPassword -Reset and either stored with Set-Secret
        (-VaultName) or returned as a SecureString. It is never printed.

    .EXAMPLE
        $r = Reset-SOADPassword -Identity jsmith -TicketId INC-20311 -IdentityVerifiedBy CallbackToRegisteredNumber -Unlock
        # Read it out to the verified user, then clear the variable:
        $r.TemporaryPassword | ConvertFrom-SecureString -AsPlainText
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'ShouldProcess is called for every change through Invoke-SOStep, which receives this function''s $PSCmdlet.')]
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('SupportOps.AdResult')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('SamAccountName')]
        [string] $Identity,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $TicketId,

        [Parameter(Mandatory)]
        [ValidateSet('CallbackToRegisteredNumber', 'ManagerConfirmation', 'InPersonWithId', 'VerifiedInTeamsVideo')]
        [string] $IdentityVerifiedBy,

        [switch] $Unlock,

        [string] $VaultName,

        [string] $Server,

        [string] $AuditLogPath = $script:DefaultAuditLogPath
    )

    begin {
        Assert-SOCommand -Module 'ActiveDirectory (RSAT)' -Name @('Get-ADUser', 'Set-ADAccountPassword', 'Set-ADUser', 'Unlock-ADAccount')
    }

    process {
        $adParams = @{ Identity = $Identity; ErrorAction = 'Stop' }
        if ($Server) { $adParams.Server = $Server }

        $user = Get-ADUser @adParams -Properties 'LockedOut', 'Enabled'
        $sam = $user.SamAccountName
        $context = New-SOStepContext -TicketId $TicketId -Subject $sam -AuditLogPath $AuditLogPath
        $password = New-SOTemporaryPassword

        $reset = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Reset password' -StepTarget $sam `
            -SuccessDetail "Identity verified by $IdentityVerifiedBy" -Action {
            Set-ADAccountPassword @adParams -Reset -NewPassword $password
        }

        $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Require change at next logon' -StepTarget $sam -Action {
            Set-ADUser @adParams -ChangePasswordAtLogon $true
        }

        if ($Unlock -and $user.LockedOut) {
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Unlock account' -StepTarget $sam -Action {
                Unlock-ADAccount @adParams
            }
        }

        $delivery = $null
        $returned = $null
        if ($reset.Ok) {
            $delivery = Publish-SOTemporaryCredential -UserPrincipalName $sam -Password $password -VaultName $VaultName
            if ($delivery -eq 'ReturnedAsSecureString') { $returned = $password }
        }

        $stepArray = $context.Steps.ToArray()
        [pscustomobject]@{
            PSTypeName         = 'SupportOps.AdResult'
            Action             = 'PasswordReset'
            TicketId           = $TicketId
            SamAccountName     = $sam
            IdentityVerifiedBy = $IdentityVerifiedBy
            Enabled            = [bool]$user.Enabled
            CredentialDelivery = $delivery
            TemporaryPassword  = $returned
            Status             = Get-SOOverallStatus -Steps $stepArray
            Steps              = $stepArray
        }
    }
}

function Get-SOStaleADObject {
    <#
    .SYNOPSIS
        Finds enabled AD users and computers that have not logged on for N days.

    .DESCRIPTION
        Uses lastLogonTimestamp, which replicates to every DC but can lag the
        true last logon by up to 14 days (by design). That is accurate enough
        for a 90-day review and avoids querying every DC for lastLogon.

        Objects that have never logged on are reported only if they were
        created more than -DaysInactive days ago (so last week's new starter
        is not flagged).

        This function only reports. Disabling stale objects is a change and
        should go through the change process with the owner's agreement; see
        docs/itsm/tickets/TKT-009 for the standard change used for that.

    .EXAMPLE
        Get-SOStaleADObject -ObjectType All -DaysInactive 90 -ReportPath ./stale-2026-12.html
    #>
    [CmdletBinding()]
    [OutputType('SupportOps.StaleObject', [object[]])]
    param(
        [ValidateSet('User', 'Computer', 'All')]
        [string] $ObjectType = 'All',

        [ValidateRange(1, 3650)]
        [int] $DaysInactive = 90,

        [string] $SearchBase,

        [string] $Server,

        # Regex on SamAccountName for accounts to leave out (service accounts, break-glass).
        [string] $ExcludePattern = '^(svc[-_]|krbtgt$|Guest$|breakglass)',

        # .csv or .html. Omit to only return objects.
        [string] $ReportPath,

        # Reference date. Defaults to now; tests pass a fixed value.
        [datetime] $AsOf = [datetime]::UtcNow
    )

    $needed = switch ($ObjectType) { 'User' { 'Get-ADUser' } 'Computer' { 'Get-ADComputer' } default { 'Get-ADUser', 'Get-ADComputer' } }
    Assert-SOCommand -Module 'ActiveDirectory (RSAT)' -Name $needed

    $cutoff = $AsOf.AddDays(-$DaysInactive)
    $query = @{ Filter = 'Enabled -eq $true'; ErrorAction = 'Stop' }
    if ($SearchBase) { $query.SearchBase = $SearchBase }
    if ($Server) { $query.Server = $Server }

    $candidates = [System.Collections.Generic.List[object]]::new()
    if ($ObjectType -in 'User', 'All') {
        Get-ADUser @query -Properties 'lastLogonTimestamp', 'whenCreated', 'Description' |
            ForEach-Object { $candidates.Add(@{ Type = 'User'; Object = $_ }) }
    }
    if ($ObjectType -in 'Computer', 'All') {
        Get-ADComputer @query -Properties 'lastLogonTimestamp', 'whenCreated', 'OperatingSystem', 'Description' |
            ForEach-Object { $candidates.Add(@{ Type = 'Computer'; Object = $_ }) }
    }

    $stale = foreach ($item in $candidates) {
        $o = $item.Object
        if ($ExcludePattern -and $o.SamAccountName -match $ExcludePattern) { continue }

        $lastLogon = $null
        if ($o.lastLogonTimestamp -and [int64]$o.lastLogonTimestamp -gt 0) {
            $lastLogon = [datetime]::FromFileTimeUtc([int64]$o.lastLogonTimestamp)
        }
        $created = [datetime]$o.whenCreated

        $isStale = if ($lastLogon) { $lastLogon -lt $cutoff } else { $created -lt $cutoff }
        if (-not $isStale) { continue }

        [pscustomobject]@{
            PSTypeName        = 'SupportOps.StaleObject'
            ObjectType        = $item.Type
            Name              = $o.Name
            SamAccountName    = $o.SamAccountName
            LastLogonUtc      = $lastLogon
            DaysSinceLogon    = if ($lastLogon) { [int][math]::Floor(($AsOf - $lastLogon).TotalDays) } else { $null }
            NeverLoggedOn     = -not $lastLogon
            WhenCreated       = $created
            OperatingSystem   = if ($item.Type -eq 'Computer') { $o.OperatingSystem } else { $null }
            DistinguishedName = $o.DistinguishedName
            Recommendation    = if (-not $lastLogon) { 'Never used: confirm with requester, then disable' } else { 'Confirm with owner/manager, then disable and move to the Disabled OU' }
        }
    }
    $stale = @($stale | Sort-Object -Property ObjectType, @{ Expression = { if ($null -eq $_.DaysSinceLogon) { [int]::MaxValue } else { $_.DaysSinceLogon } }; Descending = $true })

    if ($ReportPath) {
        $extension = [System.IO.Path]::GetExtension($ReportPath).ToLowerInvariant()
        $columns = 'ObjectType', 'Name', 'SamAccountName', 'LastLogonUtc', 'DaysSinceLogon', 'NeverLoggedOn', 'WhenCreated', 'OperatingSystem', 'DistinguishedName', 'Recommendation'
        switch ($extension) {
            '.csv' {
                $stale | Select-Object -Property $columns | Export-Csv -LiteralPath $ReportPath -NoTypeInformation -Encoding utf8
            }
            '.html' {
                $title = "Stale AD objects - inactive $DaysInactive+ days (as of $($AsOf.ToString('yyyy-MM-dd')))"
                $html = ConvertTo-SOHtmlTable -Title $title -Rows ($stale | Select-Object -Property $columns) `
                    -Summary "$(@($stale | Where-Object ObjectType -EQ 'User').Count) user(s), $(@($stale | Where-Object ObjectType -EQ 'Computer').Count) computer(s). Report only: nothing has been disabled."
                Set-Content -LiteralPath $ReportPath -Value $html -Encoding utf8
            }
            default { throw "ReportPath must end in .csv or .html (got '$extension')." }
        }
    }

    return $stale
}
