<#
.SYNOPSIS
    Reports inactive accounts and passwords that are about to expire.

.DESCRIPTION
    Read-only report of enabled Active Directory users. It lists:
      - Inactive accounts: no logon for more than -InactiveDays (or never logged on)
      - Expiring passwords: password expires within the next -ExpiryDays days

    Results are shown on screen and saved to two CSV files.
    This script only reads from Active Directory; it changes nothing.

.PARAMETER InactiveDays
    Days without a logon before an account counts as inactive. Default: 90

.PARAMETER ExpiryDays
    Warn about passwords that expire within this many days. Default: 14

.PARAMETER SearchBase
    Optional OU to search, for example "OU=Staff,DC=lab,DC=local". Default: whole domain.

.PARAMETER OutputFolder
    Where to save the CSV reports. Default: current folder.

.EXAMPLE
    .\Get-ADAccountHealthReport.ps1

.EXAMPLE
    .\Get-ADAccountHealthReport.ps1 -InactiveDays 60 -ExpiryDays 7 -SearchBase "OU=Staff,DC=lab,DC=local"

.NOTES
    Needs the ActiveDirectory module (RSAT). Read access is enough.
    lastLogonTimestamp is copied between domain controllers only every 9-14 days,
    so "last logon" can be up to two weeks behind. That is fine for finding inactive accounts.
#>
[CmdletBinding()]
param(
    [int]$InactiveDays = 90,
    [int]$ExpiryDays = 14,
    [string]$SearchBase,
    [string]$OutputFolder = "."
)

Import-Module ActiveDirectory -ErrorAction Stop

$now = Get-Date
$stamp = $now.ToString('yyyy-MM-dd')

$query = @{
    Filter     = 'Enabled -eq $true'
    Properties = 'LastLogonTimestamp', 'PasswordNeverExpires', 'PasswordLastSet',
                 'msDS-UserPasswordExpiryTimeComputed', 'Department', 'WhenCreated'
}
if ($SearchBase) { $query.SearchBase = $SearchBase }

$users = Get-ADUser @query

# Inactive accounts
$inactive = foreach ($u in $users) {
    $lastLogon = if ($u.LastLogonTimestamp) { [datetime]::FromFileTime($u.LastLogonTimestamp) } else { $null }
    if (-not $lastLogon -or $lastLogon -lt $now.AddDays(-$InactiveDays)) {
        [pscustomobject]@{
            Username   = $u.SamAccountName
            Name       = $u.Name
            Department = $u.Department
            LastLogon  = if ($lastLogon) { $lastLogon.ToString('yyyy-MM-dd') } else { 'Never' }
            DaysIdle   = if ($lastLogon) { [int]($now - $lastLogon).TotalDays } else { [int]($now - $u.WhenCreated).TotalDays }
        }
    }
}

# Passwords expiring soon
$expiring = foreach ($u in $users) {
    $raw = $u.'msDS-UserPasswordExpiryTimeComputed'
    # 0 = must change at next logon; very large values = never expires
    if ($u.PasswordNeverExpires -or -not $raw -or $raw -eq 0 -or $raw -ge [int64]::MaxValue) { continue }
    $expires = [datetime]::FromFileTime($raw)
    $daysLeft = [math]::Floor(($expires - $now).TotalDays)
    if ($daysLeft -ge 0 -and $daysLeft -le $ExpiryDays) {
        [pscustomobject]@{
            Username   = $u.SamAccountName
            Name       = $u.Name
            Department = $u.Department
            Expires    = $expires.ToString('yyyy-MM-dd')
            DaysLeft   = $daysLeft
        }
    }
}

$inactiveFile = Join-Path $OutputFolder "inactive-accounts-$stamp.csv"
$expiringFile = Join-Path $OutputFolder "expiring-passwords-$stamp.csv"
$inactive | Sort-Object DaysIdle -Descending | Export-Csv -Path $inactiveFile -NoTypeInformation
$expiring | Sort-Object DaysLeft | Export-Csv -Path $expiringFile -NoTypeInformation

Write-Host "`nInactive accounts (no logon for $InactiveDays+ days): $(@($inactive).Count)" -ForegroundColor Yellow
$inactive | Sort-Object DaysIdle -Descending | Format-Table -AutoSize
Write-Host "Passwords expiring in the next $ExpiryDays days: $(@($expiring).Count)" -ForegroundColor Yellow
$expiring | Sort-Object DaysLeft | Format-Table -AutoSize
Write-Host "Saved: $inactiveFile"
Write-Host "Saved: $expiringFile"
