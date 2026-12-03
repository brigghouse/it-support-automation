function ConvertTo-SOODataLiteral {
    # Escapes a value for use inside single quotes in an OData $filter.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string] $Value)
    return $Value.Replace("'", "''")
}

function Resolve-SOGroupId {
    <#
    .SYNOPSIS
        Maps group display names to object IDs. Read-only, so it also runs under -WhatIf
        and catches a typo in the department map before anything is changed.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [string[]] $DisplayName
    )

    $result = @{}
    foreach ($name in $DisplayName) {
        $literal = ConvertTo-SOODataLiteral -Value $name
        $found = @(Get-MgGroup -Filter "displayName eq '$literal'" -Property 'id,displayName' -ErrorAction Stop)
        if ($found.Count -eq 0) {
            throw "Group '$name' from the department map does not exist in the tenant."
        }
        if ($found.Count -gt 1) {
            throw "Group name '$name' is ambiguous ($($found.Count) groups). Use unique display names."
        }
        $result[$name] = $found[0].Id
    }
    return $result
}

function Get-SOSkuInventory {
    <#
    .SYNOPSIS
        Subscribed SKUs keyed by SkuPartNumber with free-unit counts.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $inventory = @{}
    foreach ($sku in @(Get-MgSubscribedSku -All -ErrorAction Stop)) {
        $enabled = [int]$sku.PrepaidUnits.Enabled
        $consumed = [int]$sku.ConsumedUnits
        $inventory[$sku.SkuPartNumber] = [pscustomobject]@{
            SkuId         = $sku.SkuId
            SkuPartNumber = $sku.SkuPartNumber
            Enabled       = $enabled
            Consumed      = $consumed
            Available     = $enabled - $consumed
        }
    }
    return $inventory
}

function Get-SOUserGroupName {
    <#
    .SYNOPSIS
        Display names and IDs of the groups a user is a direct member of.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $UserId)

    foreach ($object in @(Get-MgUserMemberOf -UserId $UserId -All -ErrorAction Stop)) {
        $type = $object.AdditionalProperties['@odata.type']
        if ($type -eq '#microsoft.graph.group') {
            [pscustomobject]@{
                Id          = $object.Id
                DisplayName = $object.AdditionalProperties['displayName']
            }
        }
    }
}
