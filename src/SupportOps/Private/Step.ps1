function Invoke-SOStep {
    <#
    .SYNOPSIS
        Runs one change under the caller's ShouldProcess, records the outcome
        on the step list and in the audit trail.
    .DESCRIPTION
        A failed step does not stop the run. The caller decides whether later
        steps still make sense (for example, the leaver keeps licences when the
        mailbox conversion failed).
        Returns a small object with Ok (bool) and Output (whatever the action
        returned).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'Deliberately calls the public caller''s ShouldProcess so -WhatIf/-Confirm apply per step.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] [System.Management.Automation.PSCmdlet] $Caller,
        [Parameter(Mandatory)] [string] $StepName,
        [Parameter(Mandatory)] [string] $StepTarget,
        [Parameter(Mandatory)] [scriptblock] $Action,
        [Parameter(Mandatory)] [hashtable] $Context,
        [string] $SuccessDetail = ''
    )

    $steps = $Context.Steps
    if (-not $Caller.ShouldProcess($StepTarget, $StepName)) {
        $steps.Add((New-SOStepResult -Step $StepName -Target $StepTarget -Status 'WhatIf' -Detail $SuccessDetail))
        return [pscustomobject]@{ Ok = $false; WhatIf = $true; Output = $null }
    }

    try {
        $output = & $Action
        $steps.Add((New-SOStepResult -Step $StepName -Target $StepTarget -Status 'Done' -Detail $SuccessDetail))
        Write-SOAuditLog -Action $StepName -Target $StepTarget -TicketId $Context.TicketId -Result 'Success' `
            -Detail @{ subject = $Context.Subject; note = $SuccessDetail } -Path $Context.AuditLogPath
        return [pscustomobject]@{ Ok = $true; WhatIf = $false; Output = $output }
    }
    catch {
        $message = $_.Exception.Message
        $steps.Add((New-SOStepResult -Step $StepName -Target $StepTarget -Status 'Failed' -Detail $message))
        Write-SOAuditLog -Action $StepName -Target $StepTarget -TicketId $Context.TicketId -Result 'Failed' `
            -Detail @{ subject = $Context.Subject; error = $message } -Path $Context.AuditLogPath
        Write-Warning "[$($Context.TicketId)] $StepName on '$StepTarget' failed: $message"
        return [pscustomobject]@{ Ok = $false; WhatIf = $false; Output = $null }
    }
}

function New-SOStepContext {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds an in-memory object; changes no system state.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [string] $TicketId,
        [Parameter(Mandatory)] [string] $Subject,
        [Parameter(Mandatory)] [string] $AuditLogPath
    )
    @{
        TicketId     = $TicketId
        Subject      = $Subject
        AuditLogPath = $AuditLogPath
        Steps        = [System.Collections.Generic.List[object]]::new()
    }
}
