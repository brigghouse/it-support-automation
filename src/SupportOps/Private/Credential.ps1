function New-SOTemporaryPassword {
    <#
    .SYNOPSIS
        Generates a random temporary password as a SecureString.
    .DESCRIPTION
        Uses the OS cryptographic RNG. Leaves out characters that are easy to
        misread when a password is read out over the phone (0/O, 1/l/I) and
        guarantees at least one upper-case letter, lower-case letter, digit and
        symbol so it passes the default Entra ID and AD complexity rules.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds an in-memory object; changes no system state.')]
    [CmdletBinding()]
    [OutputType([securestring])]
    param(
        [ValidateRange(12, 64)]
        [int] $Length = 16
    )

    $sets = @(
        'ABCDEFGHJKLMNPQRSTUVWXYZ',
        'abcdefghijkmnopqrstuvwxyz',
        '23456789',
        '!#$%*+-=?@'
    )
    $all = -join $sets
    $chars = [System.Collections.Generic.List[char]]::new()
    foreach ($set in $sets) {
        $chars.Add($set[[System.Security.Cryptography.RandomNumberGenerator]::GetInt32($set.Length)])
    }
    while ($chars.Count -lt $Length) {
        $chars.Add($all[[System.Security.Cryptography.RandomNumberGenerator]::GetInt32($all.Length)])
    }
    # Fisher-Yates shuffle so the guaranteed characters are not always first.
    for ($i = $chars.Count - 1; $i -gt 0; $i--) {
        $j = [System.Security.Cryptography.RandomNumberGenerator]::GetInt32($i + 1)
        $tmp = $chars[$i]; $chars[$i] = $chars[$j]; $chars[$j] = $tmp
    }

    $secure = [securestring]::new()
    foreach ($c in $chars) { $secure.AppendChar($c) }
    $chars.Clear()
    $secure.MakeReadOnly()
    return $secure
}

function Publish-SOTemporaryCredential {
    <#
    .SYNOPSIS
        Hands a temporary password to a secure channel. Never logs or prints it.
    .DESCRIPTION
        With -VaultName the password is stored with Set-Secret
        (Microsoft.PowerShell.SecretManagement), for example in an Azure Key
        Vault or a team password manager that the line manager or the
        service desk can read under its own access control.
        Without -VaultName nothing leaves the session: the caller gets the
        SecureString back on the result object and is expected to give it
        to the verified user by phone.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string] $UserPrincipalName,
        [Parameter(Mandatory)] [securestring] $Password,
        [string] $VaultName
    )

    if (-not $VaultName) {
        return 'ReturnedAsSecureString'
    }

    Assert-SOCommand -Name 'Set-Secret' -Module 'Microsoft.PowerShell.SecretManagement'
    $secretName = "TempCredential-$UserPrincipalName"
    Set-Secret -Name $secretName -Secret $Password -Vault $VaultName -ErrorAction Stop
    return "SecretVault:$VaultName/$secretName"
}

function ConvertFrom-SOSecureString {
    <#
    .SYNOPSIS
        Converts a SecureString to plain text only at the point an API needs it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [securestring] $SecureString
    )
    $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecureString)
    try {
        return [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    }
    finally {
        [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}
