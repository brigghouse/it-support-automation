function Test-SOIntunePolicyBaseline {
    <#
    .SYNOPSIS
        Checks Intune policy exports (Microsoft Graph JSON) against a list of required settings.

    .DESCRIPTION
        Each requirement in the baseline file names a policy @odata.type, a
        property path (dot-separated, for nested objects such as
        bitLockerSystemDrivePolicy.encryptionMethod), an operator and an
        expected value. The function returns one result per requirement, so a
        CI job (or a reviewer) can see exactly which setting drifted.

        Operators: eq, ne, ge, le, in.

    .EXAMPLE
        Test-SOIntunePolicyBaseline -PolicyPath ./intune -BaselinePath ./intune/baseline-requirements.json |
            Where-Object { -not $_.Pass }
    #>
    [CmdletBinding()]
    [OutputType('SupportOps.BaselineResult')]
    param(
        [Parameter(Mandatory)]
        [string[]] $PolicyPath,

        [Parameter(Mandatory)]
        [string] $BaselinePath
    )

    $files = foreach ($p in $PolicyPath) {
        if (Test-Path -LiteralPath $p -PathType Container) {
            Get-ChildItem -LiteralPath $p -Filter '*.json' -Recurse | Where-Object { $_.FullName -ne (Resolve-Path -LiteralPath $BaselinePath).Path }
        }
        else { Get-Item -LiteralPath $p }
    }

    $policies = foreach ($f in $files) {
        $json = Get-Content -LiteralPath $f.FullName -Raw | ConvertFrom-Json -AsHashtable
        if ($json.ContainsKey('@odata.type')) {
            [pscustomobject]@{ File = $f.Name; Type = $json['@odata.type']; Name = $json['displayName']; Data = $json }
        }
    }
    $policies = @($policies)

    $baseline = Get-Content -LiteralPath $BaselinePath -Raw | ConvertFrom-Json -AsHashtable
    foreach ($req in $baseline['requirements']) {
        $matching = @($policies | Where-Object Type -EQ $req.policyType)
        if ($matching.Count -eq 0) {
            [pscustomobject]@{
                PSTypeName = 'SupportOps.BaselineResult'
                Id = $req.id; Policy = '(none)'; Setting = $req.path; Expected = "$($req.operator) $($req.expected | ConvertTo-Json -Compress)"
                Actual = $null; Pass = $false; Reason = "No policy of type $($req.policyType) found"
            }
            continue
        }
        foreach ($policy in $matching) {
            $value = $policy.Data
            $found = $true
            foreach ($segment in $req.path.Split('.')) {
                if ($value -is [System.Collections.IDictionary] -and $value.Contains($segment)) { $value = $value[$segment] }
                else { $found = $false; $value = $null; break }
            }
            $expected = $req.expected
            $pass = $found -and $(switch ($req.operator) {
                    'eq' { $value -eq $expected }
                    'ne' { $value -ne $expected }
                    'ge' { [double]$value -ge [double]$expected }
                    'le' { [double]$value -le [double]$expected }
                    'in' { @($expected) -contains $value }
                    default { throw "Unknown operator '$($req.operator)' in requirement $($req.id)" }
                })
            [pscustomobject]@{
                PSTypeName = 'SupportOps.BaselineResult'
                Id         = $req.id
                Policy     = "$($policy.Name) ($($policy.File))"
                Setting    = $req.path
                Expected   = "$($req.operator) $($expected | ConvertTo-Json -Compress)"
                Actual     = if ($found) { $value } else { '(not set)' }
                Pass       = [bool]$pass
                Reason     = $req.reason
            }
        }
    }
}
