<#
.SYNOPSIS
    Creates Active Directory users in bulk from a CSV file (new starters).

.DESCRIPTION
    Reads one user per row from a CSV file, creates the account in the given OU,
    sets a temporary password that must be changed at first logon, and adds the
    user to the groups listed in the file. Users that already exist are skipped.
    Every result is written to a log CSV so you can check what happened.

    Supports -WhatIf: run with -WhatIf first to see what would be created.

.PARAMETER CsvPath
    CSV file with the columns: FirstName, LastName, Department, JobTitle, Groups
    Groups is optional; separate several groups with a semicolon (;).

.PARAMETER OU
    Distinguished name of the OU to create the users in,
    for example "OU=Staff,DC=lab,DC=local".

.PARAMETER LogPath
    Where to save the results. Default: .\New-BulkADUsers-<date>.csv

.EXAMPLE
    .\New-BulkADUsers.ps1 -CsvPath .\users.csv -OU "OU=Staff,DC=lab,DC=local" -WhatIf

.EXAMPLE
    .\New-BulkADUsers.ps1 -CsvPath .\users.csv -OU "OU=Staff,DC=lab,DC=local"

.NOTES
    Needs the ActiveDirectory module (RSAT) and rights to create users in the OU.
    The temporary password is asked for once and is never written to disk.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path $_ -PathType Leaf })]
    [string]$CsvPath,

    [Parameter(Mandatory)]
    [string]$OU,

    [string]$LogPath = ".\New-BulkADUsers-$(Get-Date -Format 'yyyy-MM-dd_HHmm').csv"
)

Import-Module ActiveDirectory -ErrorAction Stop

$domain = (Get-ADDomain).DNSRoot
$tempPassword = Read-Host -Prompt "Temporary password for the new users" -AsSecureString
$users = Import-Csv -Path $CsvPath
$results = @()

foreach ($row in $users) {
    $first = $row.FirstName.Trim()
    $last  = $row.LastName.Trim()

    # Username: first initial + surname, lower case, letters only (e.g. jsmith)
    $sam = (($first.Substring(0, 1) + $last) -replace '[^a-zA-Z]', '').ToLower()
    if ($sam.Length -gt 20) { $sam = $sam.Substring(0, 20) }
    $upn = "$sam@$domain"

    $result = [pscustomobject]@{
        Name     = "$first $last"
        Username = $sam
        Status   = ''
        Groups   = ''
        Message  = ''
    }

    if (Get-ADUser -Filter "SamAccountName -eq '$sam'" -ErrorAction SilentlyContinue) {
        $result.Status  = 'Skipped'
        $result.Message = 'A user with this username already exists'
        $results += $result
        Write-Warning "$sam already exists, skipped"
        continue
    }

    $params = @{
        Name                  = "$first $last"
        GivenName             = $first
        Surname               = $last
        DisplayName           = "$first $last"
        SamAccountName        = $sam
        UserPrincipalName     = $upn
        Department            = $row.Department
        Title                 = $row.JobTitle
        Path                  = $OU
        AccountPassword       = $tempPassword
        ChangePasswordAtLogon = $true
        Enabled               = $true
    }

    if ($PSCmdlet.ShouldProcess($upn, 'Create user')) {
        try {
            New-ADUser @params -ErrorAction Stop
            $result.Status = 'Created'

            $added = @()
            if ($row.Groups) {
                foreach ($group in ($row.Groups -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
                    try {
                        Add-ADGroupMember -Identity $group -Members $sam -ErrorAction Stop
                        $added += $group
                    }
                    catch {
                        $result.Message += "Could not add to group '$group'. "
                    }
                }
            }
            $result.Groups = $added -join ';'
            Write-Host "Created $upn" -ForegroundColor Green
        }
        catch {
            $result.Status  = 'Failed'
            $result.Message = $_.Exception.Message
            Write-Warning "Failed to create ${sam}: $($_.Exception.Message)"
        }
    }
    else {
        $result.Status = 'WhatIf'
    }

    $results += $result
}

$results | Export-Csv -Path $LogPath -NoTypeInformation
$results | Format-Table -AutoSize
Write-Host "Results saved to $LogPath"
