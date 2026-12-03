function Set-SOUserMove {
    <#
    .SYNOPSIS
        Mover: changes a user's department and swaps the department groups and licences.

    .DESCRIPTION
        Works out the difference between the old and the new department in the
        department map:
          - adds groups/licences the new department has and the old one did not;
          - removes groups/licences only the old department had.
        Groups that are not in the map (project teams, shared mailboxes granted
        by ticket) are never touched; _AllStaff entitlements are never removed.

        Use -KeepPreviousAccess when the manager has asked for a handover
        period: old groups are left in place and the step is marked Skipped
        so the follow-up removal can be scheduled.

    .EXAMPLE
        Set-SOUserMove -Identity maria.lopez@contoso.co.uk -NewDepartment Finance `
            -NewJobTitle 'Accounts Assistant' -TicketId SR-10457 -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('SupportOps.JmlResult')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('UserPrincipalName')]
        [string] $Identity,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $NewDepartment,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $NewJobTitle,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $NewManagerUpn,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $TicketId,

        [switch] $KeepPreviousAccess,

        [string] $DepartmentMapPath = $script:DefaultDepartmentMap,

        [string] $AuditLogPath = $script:DefaultAuditLogPath
    )

    begin {
        Assert-SOCommand -Module 'Microsoft.Graph' -Name @(
            'Get-MgUser', 'Update-MgUser', 'Get-MgGroup', 'Get-MgUserMemberOf', 'New-MgGroupMember',
            'Remove-MgGroupMemberByRef', 'Get-MgSubscribedSku', 'Get-MgUserLicenseDetail',
            'Set-MgUserLicense', 'Set-MgUserManagerByRef'
        )
        $map = Get-SODepartmentMap -Path $DepartmentMapPath
        $skuInventory = Get-SOSkuInventory
    }

    process {
        $context = New-SOStepContext -TicketId $TicketId -Subject $Identity -AuditLogPath $AuditLogPath
        $steps = $context.Steps

        $user = Get-MgUser -UserId $Identity -Property 'id,displayName,userPrincipalName,department,jobTitle' -ErrorAction Stop
        $userId = $user.Id
        $oldDepartment = $user.Department

        $new = Get-SODepartmentEntitlement -Map $map -Department $NewDepartment
        $old = $null
        if ($oldDepartment -and $map.ContainsKey($oldDepartment) -and $oldDepartment -ne '_AllStaff') {
            $old = Get-SODepartmentEntitlement -Map $map -Department $oldDepartment
        }
        else {
            $steps.Add((New-SOStepResult -Step 'Read current department' -Target $Identity -Status 'Skipped' `
                        -Detail "Current department '$oldDepartment' is not in the map; no groups will be removed"))
        }
        $oldGroups = if ($old) { $old.Groups } else { @() }
        $oldLicences = if ($old) { $old.Licences } else { @() }

        $current = @(Get-SOUserGroupName -UserId $userId)
        $currentNames = @($current.DisplayName)
        $groupsToAdd = @($new.Groups | Where-Object { $_ -notin $currentNames })
        $groupsToRemove = @($oldGroups | Where-Object { $_ -notin $new.Groups -and $_ -in $currentNames })

        $currentSkus = @(Get-MgUserLicenseDetail -UserId $userId -All -ErrorAction Stop | ForEach-Object SkuPartNumber)
        $licencesToAdd = @($new.Licences | Where-Object { $_ -notin $currentSkus })
        $licencesToRemove = @($oldLicences | Where-Object { $_ -notin $new.Licences -and $_ -in $currentSkus })

        # Profile attributes
        $update = @{ department = $new.Department }
        if ($NewJobTitle) { $update.jobTitle = $NewJobTitle }
        $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Update department/job title' -StepTarget $Identity `
            -SuccessDetail "$oldDepartment -> $($new.Department)" -Action {
            Update-MgUser -UserId $userId -BodyParameter $update -ErrorAction Stop
        }

        if ($NewManagerUpn) {
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Set manager' -StepTarget $Identity `
                -SuccessDetail $NewManagerUpn -Action {
                $manager = Get-MgUser -UserId $NewManagerUpn -Property 'id' -ErrorAction Stop
                Set-MgUserManagerByRef -UserId $userId -BodyParameter @{
                    '@odata.id' = "https://graph.microsoft.com/v1.0/users/$($manager.Id)"
                } -ErrorAction Stop
            }
        }

        if ($groupsToAdd.Count -gt 0) {
            $addIds = Resolve-SOGroupId -DisplayName $groupsToAdd
            foreach ($groupName in $groupsToAdd) {
                $groupId = $addIds[$groupName]
                $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Add to group' -StepTarget $groupName `
                    -SuccessDetail $Identity -Action {
                    New-MgGroupMember -GroupId $groupId -DirectoryObjectId $userId -ErrorAction Stop
                }
            }
        }

        foreach ($groupName in $groupsToRemove) {
            if ($KeepPreviousAccess) {
                $steps.Add((New-SOStepResult -Step 'Remove from group' -Target $groupName -Status 'Skipped' `
                            -Detail 'Kept for handover (-KeepPreviousAccess); schedule removal'))
                continue
            }
            $groupId = ($current | Where-Object DisplayName -EQ $groupName | Select-Object -First 1).Id
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Remove from group' -StepTarget $groupName `
                -SuccessDetail $Identity -Action {
                Remove-MgGroupMemberByRef -GroupId $groupId -DirectoryObjectId $userId -ErrorAction Stop
            }
        }

        foreach ($skuName in $licencesToAdd) {
            $sku = $skuInventory[$skuName]
            if (-not $sku -or $sku.Available -le 0) {
                $steps.Add((New-SOStepResult -Step 'Assign licence' -Target $skuName -Status 'Failed' -Detail 'No free licence of this SKU'))
                continue
            }
            $skuId = $sku.SkuId
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Assign licence' -StepTarget $skuName `
                -SuccessDetail $Identity -Action {
                Set-MgUserLicense -UserId $userId -AddLicenses @(@{ SkuId = $skuId }) -RemoveLicenses @() -ErrorAction Stop
            }
        }

        foreach ($skuName in $licencesToRemove) {
            if ($KeepPreviousAccess) {
                $steps.Add((New-SOStepResult -Step 'Remove licence' -Target $skuName -Status 'Skipped' -Detail 'Kept for handover (-KeepPreviousAccess)'))
                continue
            }
            $skuId = $skuInventory[$skuName].SkuId
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Remove licence' -StepTarget $skuName `
                -SuccessDetail $Identity -Action {
                Set-MgUserLicense -UserId $userId -AddLicenses @() -RemoveLicenses @($skuId) -ErrorAction Stop
            }
        }

        if ($steps.Count -eq 0) {
            $steps.Add((New-SOStepResult -Step 'Compare entitlements' -Target $Identity -Status 'Skipped' -Detail 'Nothing to change'))
        }

        $stepArray = $steps.ToArray()
        [pscustomobject]@{
            PSTypeName        = 'SupportOps.JmlResult'
            Action            = 'Mover'
            TicketId          = $TicketId
            DisplayName       = $user.DisplayName
            UserPrincipalName = $Identity
            UserId            = $userId
            Department        = $new.Department
            PreviousDepartment = $oldDepartment
            GroupsAdded       = $groupsToAdd
            GroupsRemoved     = $(if ($KeepPreviousAccess) { @() } else { $groupsToRemove })
            Status            = Get-SOOverallStatus -Steps $stepArray
            Steps             = $stepArray
        }
    }
}
