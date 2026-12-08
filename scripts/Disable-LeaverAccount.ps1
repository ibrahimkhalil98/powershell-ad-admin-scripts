<#
.SYNOPSIS
    Offboards a leaver in Active Directory.

.DESCRIPTION
    For the given user:
      1. Saves the user's group memberships to a CSV file (so access can be restored if needed)
      2. Disables the account
      3. Removes the user from every group except Domain Users
      4. Adds a note to the description with the leaving date
      5. Moves the account to the Leavers OU

    The account is disabled, not deleted, so it can be checked or restored later.
    Supports -WhatIf: run with -WhatIf first to see what would change.

.PARAMETER Username
    The leaver's username (sAMAccountName), for example jsmith.

.PARAMETER LeaversOU
    Distinguished name of the OU for disabled leavers,
    for example "OU=Leavers,DC=lab,DC=local".

.PARAMETER BackupFolder
    Where to save the group membership backup. Default: .\leaver-backups

.EXAMPLE
    .\Disable-LeaverAccount.ps1 -Username jsmith -LeaversOU "OU=Leavers,DC=lab,DC=local" -WhatIf

.EXAMPLE
    .\Disable-LeaverAccount.ps1 -Username jsmith -LeaversOU "OU=Leavers,DC=lab,DC=local"

.NOTES
    Needs the ActiveDirectory module (RSAT) and rights to manage the user and groups.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string]$Username,

    [Parameter(Mandatory)]
    [string]$LeaversOU,

    [string]$BackupFolder = ".\leaver-backups"
)

Import-Module ActiveDirectory -ErrorAction Stop

$user = Get-ADUser -Identity $Username -Properties MemberOf, Description -ErrorAction Stop
$today = Get-Date -Format 'yyyy-MM-dd'

# 1. Save current group memberships before anything changes
$groups = $user.MemberOf | ForEach-Object { Get-ADGroup -Identity $_ }
if (-not (Test-Path $BackupFolder)) { New-Item -ItemType Directory -Path $BackupFolder | Out-Null }
$backupFile = Join-Path $BackupFolder "$Username-groups-$today.csv"
$groups | Select-Object Name, DistinguishedName | Export-Csv -Path $backupFile -NoTypeInformation
Write-Host "Saved $($groups.Count) group memberships to $backupFile"

# 2. Disable the account
if ($PSCmdlet.ShouldProcess($Username, 'Disable account')) {
    Disable-ADAccount -Identity $user
    Write-Host "Disabled $Username" -ForegroundColor Yellow
}

# 3. Remove group memberships (Domain Users is the primary group and stays)
foreach ($group in $groups) {
    if ($PSCmdlet.ShouldProcess("$Username from $($group.Name)", 'Remove group membership')) {
        Remove-ADGroupMember -Identity $group -Members $user -Confirm:$false
        Write-Host "Removed from $($group.Name)"
    }
}

# 4. Note the leaving date in the description
$note = "Leaver - disabled $today"
if ($user.Description) { $note = "$note | $($user.Description)" }
if ($PSCmdlet.ShouldProcess($Username, "Set description to '$note'")) {
    Set-ADUser -Identity $user -Description $note
}

# 5. Move to the Leavers OU
if ($PSCmdlet.ShouldProcess($Username, "Move to $LeaversOU")) {
    Move-ADObject -Identity $user.DistinguishedName -TargetPath $LeaversOU
    Write-Host "Moved $Username to $LeaversOU" -ForegroundColor Green
}

Write-Host "Done. Group backup: $backupFile"
