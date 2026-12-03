function New-SOUser {
    <#
    .SYNOPSIS
        Joiner: creates a Microsoft 365 user from an HR row, adds department
        groups, assigns licences and hands the temporary password to a secure channel.

    .DESCRIPTION
        Expects one object per new starter, normally from Import-Csv. Required
        columns: GivenName, Surname, Department, JobTitle, UsageLocation.
        Optional: ManagerUpn, EmployeeId, StartDate.

        Steps, in order:
          1. Validate the row and work out a unique UPN (accents removed, a
             number added if the name is already taken).
          2. Look up the department's groups and licences and check that the
             groups exist and that a free licence is available (read-only, so
             this also runs under -WhatIf).
          3. Create the account (forced password change at first sign-in).
          4. Set the manager, add groups, assign licences.
          5. Store the temporary password with Set-Secret if -VaultName is
             given, otherwise return it as a SecureString.

        The temporary password is never written to the audit log, the
        verbose stream, the warning stream or the result as plain text.

    .PARAMETER InputObject
        HR row (see examples/new-starters.csv).

    .PARAMETER Domain
        UPN suffix, for example contoso.co.uk.

    .PARAMETER TicketId
        Service request reference. Recorded on every audit entry.

    .PARAMETER VaultName
        SecretManagement vault that receives the temporary password.

    .EXAMPLE
        Import-Csv ./examples/new-starters.csv |
            New-SOUser -Domain contoso.co.uk -TicketId SR-10422 -WhatIf

        Dry run: shows the UPN, groups and licences each starter would get,
        checks that the groups and licences exist, and changes nothing.

    .EXAMPLE
        Import-Csv ./starters.csv |
            New-SOUser -Domain contoso.co.uk -TicketId SR-10422 -VaultName HelpdeskVault |
            Format-Table UserPrincipalName, Status, CredentialDelivery
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'ShouldProcess is called for every change through Invoke-SOStep, which receives this function''s $PSCmdlet.')]
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('SupportOps.JmlResult')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [psobject] $InputObject,

        [Parameter(Mandatory)]
        [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9\-\.]+\.[a-zA-Z]{2,}$')]
        [string] $Domain,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $TicketId,

        [string] $DepartmentMapPath = $script:DefaultDepartmentMap,

        [string] $VaultName,

        [string] $AuditLogPath = $script:DefaultAuditLogPath
    )

    begin {
        Assert-SOCommand -Module 'Microsoft.Graph' -Name @(
            'Get-MgUser', 'New-MgUser', 'Get-MgGroup', 'New-MgGroupMember',
            'Get-MgSubscribedSku', 'Set-MgUserLicense', 'Set-MgUserManagerByRef'
        )
        $map = Get-SODepartmentMap -Path $DepartmentMapPath
        $skuInventory = Get-SOSkuInventory
        # Licences assigned during this run, so a batch of starters cannot
        # over-commit the last free licence.
        $plannedLicenceUse = @{}
    }

    process {
        $row = $InputObject
        $displayName = "$($row.GivenName) $($row.Surname)".Trim()
        $context = New-SOStepContext -TicketId $TicketId -Subject $displayName -AuditLogPath $AuditLogPath
        $steps = $context.Steps

        $result = [ordered]@{
            PSTypeName         = 'SupportOps.JmlResult'
            Action             = 'Joiner'
            TicketId           = $TicketId
            DisplayName        = $displayName
            UserPrincipalName  = $null
            UserId             = $null
            Department         = $row.Department
            Status             = $null
            Steps              = $null
            CredentialDelivery = $null
            TemporaryPassword  = $null
        }

        # 1. Validate
        $problems = @()
        foreach ($field in 'GivenName', 'Surname', 'Department', 'JobTitle', 'UsageLocation') {
            if (-not $row.PSObject.Properties[$field] -or [string]::IsNullOrWhiteSpace($row.$field)) {
                $problems += "missing $field"
            }
        }
        if ($row.PSObject.Properties['UsageLocation'] -and $row.UsageLocation -and $row.UsageLocation -notmatch '^[A-Za-z]{2}$') {
            $problems += "UsageLocation must be a two-letter country code (got '$($row.UsageLocation)')"
        }
        $entitlement = $null
        if ($problems.Count -eq 0) {
            try {
                $entitlement = Get-SODepartmentEntitlement -Map $map -Department $row.Department -IncludeAllStaff
            }
            catch {
                $problems += $_.Exception.Message
            }
        }
        if ($problems.Count -gt 0) {
            $steps.Add((New-SOStepResult -Step 'Validate HR row' -Target $displayName -Status 'Failed' -Detail ($problems -join '; ')))
            $result.Status = 'Failed'
            $result.Steps = $steps.ToArray()
            return [pscustomobject]$result
        }
        $steps.Add((New-SOStepResult -Step 'Validate HR row' -Target $displayName -Status 'Done'))

        # 2. Unique UPN
        $given = ConvertTo-SOAsciiName -Name $row.GivenName
        $surname = ConvertTo-SOAsciiName -Name $row.Surname
        $baseAlias = "$given.$surname"
        $alias = $baseAlias
        for ($n = 2; $n -le 9; $n++) {
            $candidate = "$alias@$Domain"
            $existing = Get-MgUser -Filter "userPrincipalName eq '$(ConvertTo-SOODataLiteral $candidate)'" -ErrorAction Stop
            if (-not $existing) { break }
            $alias = "$baseAlias$n"
        }
        $upn = "$alias@$Domain"
        $result.UserPrincipalName = $upn
        $context.Subject = $upn

        # Read-only checks that must pass before anything is created.
        try {
            $groupIds = Resolve-SOGroupId -DisplayName $entitlement.Groups
        }
        catch {
            $steps.Add((New-SOStepResult -Step 'Check department groups' -Target $row.Department -Status 'Failed' -Detail $_.Exception.Message))
            $result.Status = 'Failed'
            $result.Steps = $steps.ToArray()
            return [pscustomobject]$result
        }
        $steps.Add((New-SOStepResult -Step 'Check department groups' -Target $row.Department -Status 'Done' -Detail ($entitlement.Groups -join ', ')))

        # 3. Create the account
        $password = New-SOTemporaryPassword
        $body = @{
            accountEnabled    = $true
            displayName       = $displayName
            givenName         = $row.GivenName
            surname           = $row.Surname
            mailNickname      = $alias
            userPrincipalName = $upn
            department        = $entitlement.Department
            jobTitle          = $row.JobTitle
            usageLocation     = $row.UsageLocation.ToUpperInvariant()
            passwordProfile   = @{
                forceChangePasswordNextSignIn = $true
                password                      = $null
            }
        }
        if ($row.PSObject.Properties['EmployeeId'] -and $row.EmployeeId) {
            $body.employeeId = [string]$row.EmployeeId
        }

        $create = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Create user' -StepTarget $upn `
            -SuccessDetail "UsageLocation $($body.usageLocation); password change forced at first sign-in" -Action {
            $body.passwordProfile.password = ConvertFrom-SOSecureString -SecureString $password
            try {
                New-MgUser -BodyParameter $body -ErrorAction Stop
            }
            finally {
                # Do not keep the plain-text copy around once Graph has it.
                $body.passwordProfile.password = $null
            }
        }
        $userId = if ($create.Ok) { $create.Output.Id } else { $null }
        $result.UserId = $userId

        if (-not $create.Ok -and -not $create.WhatIf) {
            $result.Status = Get-SOOverallStatus -Steps $steps.ToArray()
            $result.Steps = $steps.ToArray()
            return [pscustomobject]$result
        }

        # 4a. Manager
        if ($row.PSObject.Properties['ManagerUpn'] -and $row.ManagerUpn) {
            $managerUpn = $row.ManagerUpn
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Set manager' -StepTarget $upn `
                -SuccessDetail $managerUpn -Action {
                $manager = Get-MgUser -UserId $managerUpn -Property 'id' -ErrorAction Stop
                Set-MgUserManagerByRef -UserId $userId -BodyParameter @{
                    '@odata.id' = "https://graph.microsoft.com/v1.0/users/$($manager.Id)"
                } -ErrorAction Stop
            }
        }

        # 4b. Groups
        foreach ($groupName in $entitlement.Groups) {
            $groupId = $groupIds[$groupName]
            $null = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Add to group' -StepTarget $groupName `
                -SuccessDetail $upn -Action {
                New-MgGroupMember -GroupId $groupId -DirectoryObjectId $userId -ErrorAction Stop
            }
        }

        # 4c. Licences (checks free units first)
        foreach ($skuName in $entitlement.Licences) {
            $sku = $skuInventory[$skuName]
            if (-not $sku) {
                $steps.Add((New-SOStepResult -Step 'Assign licence' -Target $skuName -Status 'Failed' -Detail 'SKU is not subscribed in this tenant'))
                continue
            }
            $alreadyPlanned = [int]$plannedLicenceUse[$skuName]
            if (($sku.Available - $alreadyPlanned) -le 0) {
                $steps.Add((New-SOStepResult -Step 'Assign licence' -Target $skuName -Status 'Failed' `
                            -Detail "No free licences ($($sku.Consumed)/$($sku.Enabled) used). Raise a purchase request before the start date."))
                continue
            }
            $skuId = $sku.SkuId
            $assigned = Invoke-SOStep -Caller $PSCmdlet -Context $context -StepName 'Assign licence' -StepTarget $skuName `
                -SuccessDetail $upn -Action {
                Set-MgUserLicense -UserId $userId -AddLicenses @(@{ SkuId = $skuId }) -RemoveLicenses @() -ErrorAction Stop
            }
            if ($assigned.Ok -or $assigned.WhatIf) {
                $plannedLicenceUse[$skuName] = $alreadyPlanned + 1
            }
        }

        # 5. Credential delivery
        if ($create.Ok) {
            try {
                $delivery = Publish-SOTemporaryCredential -UserPrincipalName $upn -Password $password -VaultName $VaultName
                $result.CredentialDelivery = $delivery
                if ($delivery -eq 'ReturnedAsSecureString') { $result.TemporaryPassword = $password }
                $steps.Add((New-SOStepResult -Step 'Deliver temporary password' -Target $upn -Status 'Done' -Detail $delivery))
                Write-SOAuditLog -Action 'Deliver temporary password' -Target $upn -TicketId $TicketId -Result 'Success' `
                    -Detail @{ channel = $delivery } -Path $AuditLogPath
            }
            catch {
                $steps.Add((New-SOStepResult -Step 'Deliver temporary password' -Target $upn -Status 'Failed' -Detail $_.Exception.Message))
                $result.TemporaryPassword = $password
                $result.CredentialDelivery = 'ReturnedAsSecureString (vault write failed)'
            }
        }
        else {
            $steps.Add((New-SOStepResult -Step 'Deliver temporary password' -Target $upn -Status 'WhatIf' `
                        -Detail $(if ($VaultName) { "Set-Secret to vault $VaultName" } else { 'Returned as SecureString' })))
        }

        $result.Steps = $steps.ToArray()
        $result.Status = Get-SOOverallStatus -Steps $result.Steps
        [pscustomobject]$result
    }
}
