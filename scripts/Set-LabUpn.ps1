<#
.SYNOPSIS
    Adds a UPN suffix to the forest and moves lab users onto it before cloud sync.
.EXAMPLE
    .\Set-LabUpn.ps1 -Suffix contoso.onmicrosoft.com -WhatIf
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-z0-9-]+(\.[a-z0-9-]+)+$')]
    [string]$Suffix,

    [string]$SearchBase = 'OU=Users,OU=Lab,DC=ad,DC=davidlab,DC=internal'
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$forest = Get-ADForest
if ($forest.UPNSuffixes -notcontains $Suffix) {
    if ($PSCmdlet.ShouldProcess($forest.Name, "Add UPN suffix $Suffix")) {
        Set-ADForest -Identity $forest.Name -UPNSuffixes @{ Add = $Suffix }
    }
}

$changed = 0; $skipped = 0; $failed = 0
foreach ($u in Get-ADUser -Filter * -SearchBase $SearchBase -Properties UserPrincipalName) {
    $new = '{0}@{1}' -f $u.SamAccountName, $Suffix
    if ($u.UserPrincipalName -eq $new) { $skipped++; continue }
    try {
        if ($PSCmdlet.ShouldProcess($u.SamAccountName, "UPN $($u.UserPrincipalName) -> $new")) {
            Set-ADUser -Identity $u -UserPrincipalName $new
            $changed++
        }
    }
    catch {
        $failed++
        Write-Warning "$($u.SamAccountName): $($_.Exception.Message)"
    }
}
"Changed: $changed  Skipped: $skipped  Failed: $failed"
