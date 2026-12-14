<#
.SYNOPSIS
    Creates lab users from a CSV in OU=Users,OU=Lab and adds each to its GG-<Department> group.
.DESCRIPTION
    Idempotent: existing users are skipped. The initial password is prompted for at run time
    and never stored. Supports -WhatIf.
.EXAMPLE
    .\New-LabUsers.ps1 -CsvPath .\lab-users.csv -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param([Parameter(Mandatory)][string]$CsvPath)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$usersOu   = 'OU=Users,OU=Lab,DC=ad,DC=davidlab,DC=internal'
$upnSuffix = (Get-ADDomain).DNSRoot
$validDept = 'IT','HR','Finance','Sales'

if (-not (Test-Path -LiteralPath $CsvPath)) { throw "CSV not found: $CsvPath" }
$rows = @(Import-Csv -LiteralPath $CsvPath)
if ($rows.Count -eq 0) { throw 'CSV has no rows.' }

$password = Read-Host 'Initial password for new users' -AsSecureString

$created = 0; $skipped = 0; $failed = @()
foreach ($r in $rows) {
    try {
        if ($r.Department -notin $validDept) { throw "Unknown department '$($r.Department)'" }
        $sam = (("$($r.GivenName).$($r.Surname)").ToLower() -replace '[^a-z.]', '')
        if ($sam.Length -gt 20) { $sam = $sam.Substring(0, 20) }

        if (Get-ADUser -Filter "SamAccountName -eq '$sam'") {
            Write-Host "skipped  $sam (exists)"; $skipped++; continue
        }
        if ($PSCmdlet.ShouldProcess($sam, "Create in $usersOu and add to GG-$($r.Department)")) {
            New-ADUser -Name "$($r.GivenName) $($r.Surname)" -GivenName $r.GivenName -Surname $r.Surname `
                -DisplayName "$($r.GivenName) $($r.Surname)" -SamAccountName $sam `
                -UserPrincipalName "$sam@$upnSuffix" -Department $r.Department -Path $usersOu `
                -AccountPassword $password -Enabled $true -ChangePasswordAtLogon $false -PasswordNeverExpires $true
            Add-ADGroupMember -Identity "GG-$($r.Department)" -Members $sam
            Write-Host "created  $sam -> GG-$($r.Department)"
            $created++
        }
    }
    catch {
        $failed += "$($r.GivenName) $($r.Surname): $($_.Exception.Message)"
    }
}
Write-Host "`nCreated: $created  Skipped: $skipped  Failed: $($failed.Count)"
$failed | ForEach-Object { Write-Warning $_ }
