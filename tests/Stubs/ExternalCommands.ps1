<#
    Stand-ins for the external cmdlets SupportOps calls (Microsoft Graph,
    Exchange Online, ActiveDirectory, SecretManagement).

    Pester can only Mock a command that exists. The stubs are defined as
    global functions every time, even where the real module is installed:
    functions take precedence over cmdlets, so a test run on an admin
    workstation that is signed in to a real tenant still cannot reach it.
    Every stub throws if it is called without a Mock, so an un-mocked
    external call fails the test loudly instead of silently passing.

    Parameter names match the real cmdlets so ParameterFilter and
    Should -Invoke assertions check the same arguments production code sends.
#>

$stubs = @{
    # Microsoft.Graph.Users / Groups / Identity.DirectoryManagement
    'Get-MgUser'                        = 'param([string]$UserId, [string]$Filter, [string[]]$Property, [switch]$All)'
    'New-MgUser'                        = 'param([hashtable]$BodyParameter)'
    'Update-MgUser'                     = 'param([string]$UserId, [hashtable]$BodyParameter)'
    'Revoke-MgUserSignInSession'        = 'param([string]$UserId)'
    'Get-MgGroup'                       = 'param([string]$GroupId, [string]$Filter, [string[]]$Property, [switch]$All)'
    'New-MgGroupMember'                 = 'param([string]$GroupId, [string]$DirectoryObjectId)'
    'Remove-MgGroupMemberByRef'         = 'param([string]$GroupId, [string]$DirectoryObjectId)'
    'Get-MgUserMemberOf'                = 'param([string]$UserId, [switch]$All)'
    'Get-MgSubscribedSku'               = 'param([switch]$All)'
    'Get-MgUserLicenseDetail'           = 'param([string]$UserId, [switch]$All)'
    'Set-MgUserLicense'                 = 'param([string]$UserId, [object[]]$AddLicenses, [object[]]$RemoveLicenses)'
    'Set-MgUserManagerByRef'            = 'param([string]$UserId, [hashtable]$BodyParameter)'
    # ExchangeOnlineManagement
    'Set-Mailbox'                       = 'param([string]$Identity, [string]$Type, [bool]$HiddenFromAddressListsEnabled)'
    'Set-MailboxAutoReplyConfiguration' = 'param([string]$Identity, [string]$AutoReplyState, [string]$InternalMessage, [string]$ExternalMessage, [string]$ExternalAudience)'
    'Add-MailboxPermission'             = 'param([string]$Identity, [string]$User, [string[]]$AccessRights, [string]$InheritanceType, [bool]$AutoMapping)'
    # ActiveDirectory (RSAT)
    'Get-ADUser'                        = 'param([string]$Identity, [string]$Filter, [string[]]$Properties, [string]$SearchBase, [string]$Server)'
    'Get-ADComputer'                    = 'param([string]$Identity, [string]$Filter, [string[]]$Properties, [string]$SearchBase, [string]$Server)'
    'Unlock-ADAccount'                  = 'param([string]$Identity, [string]$Server)'
    'Set-ADAccountPassword'             = 'param([string]$Identity, [switch]$Reset, [securestring]$NewPassword, [string]$Server)'
    'Set-ADUser'                        = 'param([string]$Identity, [bool]$ChangePasswordAtLogon, [string]$Server)'
    # Microsoft.PowerShell.SecretManagement
    'Set-Secret'                        = 'param([string]$Name, [object]$Secret, [string]$Vault)'
}

foreach ($name in $stubs.Keys) {
    $body = "[CmdletBinding()] $($stubs[$name]) throw 'Stub $name was called without a Mock.'"
    Set-Item -Path "function:global:$name" -Value ([scriptblock]::Create($body))
}
