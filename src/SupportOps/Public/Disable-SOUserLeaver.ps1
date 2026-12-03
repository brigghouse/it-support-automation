function Disable-SOUserLeaver {
    <#
    .SYNOPSIS
        Leaver: blocks sign-in, revokes sessions, keeps the mailbox as a shared
        mailbox, sets an out-of-office reply, then removes groups and licences.

    .DESCRIPTION
        The order matters and follows common Microsoft 365 leaver practice:

          1. Snapshot groups and licences (kept on the result and in the audit
             trail, so access can be restored if HR reverses the decision).
          2. Block sign-in (accountEnabled = false).
          3. Revoke refresh tokens and session cookies.
          4. Convert the mailbox to a shared mailbox and hide it from the
             global address list, so colleagues stop picking the leaver.
          5. Set the automatic reply.
          6. Optionally give the manager Full Access to the mailbox.
          7. Remove group memberships.
          8. Remove licences - ONLY if step 4 succeeded. Removing the licence
             from a user mailbox that was not converted starts the 30-day
             deletion of its data, so the function refuses to do that.

        Every step is recorded; a failed step does not hide the others.

    .EXAMPLE
        Disable-SOUserLeaver -Identity tom.reed@contoso.co.uk -TicketId SR-10501 `
            -DelegateMailboxTo sarah.khan@contoso.co.uk -WhatIf

    .EXAMPLE
        Disable-SOUserLeaver -Identity tom.reed@contoso.co.uk -TicketId SR-10501 `
            -SnapshotPath ./leavers -Confirm:$false
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('SupportOps.JmlResult')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('UserPrincipalName')]
        [string] $Identity,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $TicketId,

        [string] $OutOfOfficeMessage,

        [string] $DelegateMailboxTo,

        [string] $SnapshotPath,

        [string] $AuditLogPath = $script:DefaultAuditLogPath
    )

    begin {
        Assert-SOCommand -Module 'Microsoft.Graph' -Name @(
            'Get-MgUser', 'Update-MgUser', 'Revoke-MgUserSignInSession', 'Get-MgUserMemberOf',
            'Remove-MgGroupMemberByRef', 'Get-MgUserLicenseDetail', 'Set-MgUserLicense'
        )
        Assert-SOCommand -Module 'ExchangeOnlineManagement' -Name @(
            'Set-Mailbox', 'Set-MailboxAutoReplyConfiguration', 'Add-MailboxPermission'
        )
    }

    process {
        $context = New-SOStepContext -TicketId $TicketId -Subject $Identity -AuditLogPath $AuditLogPath
        $steps = $context.Steps

        $user = Get-MgUser -UserId $Identity -Property 'id,displayName,userPrincipalName,accountEnabled,mail' -ErrorAction Stop
        $userId = $user.Id

        # 1. Snapshot before any change
        $groups = @(Get-SOUserGroupName -UserId $userId)
        $licences = @(Get-MgUserLicenseDetail -UserId $userId -All -ErrorAction Stop)
        $snapshot = [pscustomobject]@{
            UserPrincipalName = $Identity
            TakenUtc          = [DateTime]::UtcNow.ToString('o')
            Groups            = @($groups.DisplayName)
            Licences          = @($licences.SkuPartNumber)
        }
        $steps.Add((New-SOStepResult -Step 'Snapshot access' -Target $Identity -Status 'Done' `
                    -Detail "$($groups.Count) group(s), $($licences.Count) licence(s)"))
        if (-not $WhatIfPreference) {
            Write-SOAuditLog -Action 'Snapshot access' -Target $Identity -TicketId $TicketId -Result 'Success' `
                -Detail @{ groups = $snapshot.Groups; licences = $snapshot.Licences } -Path $AuditLogPath
        }
        if ($SnapshotPath -and -not $WhatIfPreference) {
            $null = New-Item -ItemType Directory -Path $SnapshotPath -Force -Confirm:$false
            $file = Join-Path -Path $SnapshotPath -ChildPath "$($Identity.Replace('@', '_'))-$TicketId.json"
            $snapshot | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $file -Encoding utf8 -Confirm:$false
        }

        # 2. Block sign-in
        $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Block sign-in' -StepTarget $Identity -Action {
            Update-MgUser -UserId $userId -BodyParameter @{ accountEnabled = $false } -ErrorAction Stop
        }

        # 3. Revoke sessions
        $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Revoke sessions' -StepTarget $Identity `
            -SuccessDetail 'Refresh tokens invalidated; access tokens expire within about an hour' -Action {
            $null = Revoke-MgUserSignInSession -UserId $userId -ErrorAction Stop
        }

        # 4. Shared mailbox
        $converted = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Convert mailbox to shared' -StepTarget $Identity -Action {
            Set-Mailbox -Identity $Identity -Type Shared -ErrorAction Stop
        }
        $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Hide from address lists' -StepTarget $Identity -Action {
            Set-Mailbox -Identity $Identity -HiddenFromAddressListsEnabled $true -ErrorAction Stop
        }

        # 5. Automatic reply
        if (-not $OutOfOfficeMessage) {
            $contact = if ($DelegateMailboxTo) { $DelegateMailboxTo } else { 'the main office' }
            $OutOfOfficeMessage = "Thank you for your email. $($user.DisplayName) no longer works for the company. Please contact $contact for help."
        }
        $autoReply = $OutOfOfficeMessage
        $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Set out-of-office' -StepTarget $Identity -Action {
            Set-MailboxAutoReplyConfiguration -Identity $Identity -AutoReplyState Enabled `
                -InternalMessage $autoReply -ExternalMessage $autoReply -ExternalAudience All -ErrorAction Stop
        }

        # 6. Delegate
        if ($DelegateMailboxTo) {
            $delegate = $DelegateMailboxTo
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Grant mailbox access' -StepTarget $Identity `
                -SuccessDetail "FullAccess to $delegate" -Action {
                $null = Add-MailboxPermission -Identity $Identity -User $delegate -AccessRights FullAccess `
                    -InheritanceType All -AutoMapping $true -ErrorAction Stop
            }
        }

        # 7. Groups
        foreach ($group in $groups) {
            $groupId = $group.Id
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Remove from group' -StepTarget $group.DisplayName `
                -SuccessDetail $Identity -Action {
                Remove-MgGroupMemberByRef -GroupId $groupId -DirectoryObjectId $userId -ErrorAction Stop
            }
        }

        # 8. Licences - interlocked with step 4
        if ($licences.Count -gt 0) {
            $skuIds = @($licences.SkuId)
            $skuNames = ($licences.SkuPartNumber -join ', ')
            if ($converted.Ok -or $converted.WhatIf) {
                $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Remove licences' -StepTarget $Identity `
                    -SuccessDetail $skuNames -Action {
                    Set-MgUserLicense -UserId $userId -AddLicenses @() -RemoveLicenses $skuIds -ErrorAction Stop
                }
            }
            else {
                $steps.Add((New-SOStepResult -Step 'Remove licences' -Target $Identity -Status 'Skipped' `
                            -Detail 'Mailbox was not converted to shared; licences kept to protect mailbox data. Fix the conversion and run again.'))
                Write-SOAuditLog -Action 'Remove licences' -Target $Identity -TicketId $TicketId -Result 'Skipped' `
                    -Detail @{ reason = 'mailbox not converted' } -Path $AuditLogPath
            }
        }

        $stepArray = $steps.ToArray()
        [pscustomobject]@{
            PSTypeName        = 'SupportOps.JmlResult'
            Action            = 'Leaver'
            TicketId          = $TicketId
            DisplayName       = $user.DisplayName
            UserPrincipalName = $Identity
            UserId            = $userId
            Status            = Get-SOOverallStatus -Steps $stepArray
            Snapshot          = $snapshot
            Steps             = $stepArray
        }
    }
}
