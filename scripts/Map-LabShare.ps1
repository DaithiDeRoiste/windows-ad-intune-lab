<#
.SYNOPSIS
    Intune platform script (user context): maps S: to the on-prem LabShare.
.DESCRIPTION
    Intune platform scripts run once, unlike GPP drive maps which re-apply at every logon,
    so this is idempotent and creates a persistent mapping. Logs to %TEMP%\Map-LabShare.log.
#>
$ErrorActionPreference = 'Stop'
Start-Transcript -Path "$env:TEMP\Map-LabShare.log" -Append
$remote = '\\DC01.ad.davidlab.internal\LabShare'
try {
    $existing = Get-SmbMapping -LocalPath 'S:' -ErrorAction SilentlyContinue
    if ($existing -and $existing.RemotePath -eq $remote) {
        Write-Output 'S: already mapped correctly'
    }
    else {
        if ($existing) { Remove-SmbMapping -LocalPath 'S:' -Force }
        New-SmbMapping -LocalPath 'S:' -RemotePath $remote -Persistent $true | Out-Null
        Write-Output "Mapped S: to $remote"
    }
    (New-Object -ComObject Shell.Application).NameSpace('S:\').Self.Name = 'LabShare'
}
catch {
    Write-Error "Drive map failed: $($_.Exception.Message)"
    exit 1
}
finally { Stop-Transcript }
