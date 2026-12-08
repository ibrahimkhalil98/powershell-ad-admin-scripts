# PowerShell AD Admin Scripts

PowerShell scripts for everyday Active Directory admin work: onboarding new starters, offboarding leavers, and checking account health.

Based on the Active Directory tasks I handle as a systems administrator: setting up new starters, offboarding leavers and keeping accounts tidy.

## 📜 Scripts

| Script | What it does |
| --- | --- |
| [`New-BulkADUsers.ps1`](scripts/New-BulkADUsers.ps1) | Creates users in bulk from a CSV file, sets a temporary password they must change at first logon, adds them to their groups, and logs every result |
| [`Disable-LeaverAccount.ps1`](scripts/Disable-LeaverAccount.ps1) | Offboards a leaver: saves their group memberships, disables the account, removes groups, notes the leaving date and moves it to a Leavers OU |
| [`Get-ADAccountHealthReport.ps1`](scripts/Get-ADAccountHealthReport.ps1) | Read-only report of inactive accounts and passwords that expire soon, saved to CSV |

## ✅ Built to be safe

- **Preview first:** the scripts that change things support `-WhatIf`, so you can see exactly what would happen before running them for real.
- **Nothing deleted:** leavers are disabled, not deleted, and their group memberships are saved to a file first so access can be restored.
- **No passwords on disk:** the temporary password is typed in when the script runs and is never written to a file.
- **Read-only report:** the health report only reads from AD.
- **Logged results:** every run saves a CSV of what it did.

## 🚀 How to use

Requirements: Windows with the ActiveDirectory PowerShell module (RSAT, or run on a domain controller).

```powershell
# New starters: preview, then run
.\scripts\New-BulkADUsers.ps1 -CsvPath .\examples\users.csv -OU "OU=Staff,DC=lab,DC=local" -WhatIf
.\scripts\New-BulkADUsers.ps1 -CsvPath .\examples\users.csv -OU "OU=Staff,DC=lab,DC=local"

# A leaver: preview, then run
.\scripts\Disable-LeaverAccount.ps1 -Username dbrooks -LeaversOU "OU=Leavers,DC=lab,DC=local" -WhatIf
.\scripts\Disable-LeaverAccount.ps1 -Username dbrooks -LeaversOU "OU=Leavers,DC=lab,DC=local"

# Account health report
.\scripts\Get-ADAccountHealthReport.ps1 -InactiveDays 90 -ExpiryDays 14
```

See [`examples/users.csv`](examples/users.csv) for the CSV format. Use your own domain and OU names in place of `lab.local`.

## 🗂️ Example structure

The examples use this Active Directory layout. Change the names to match your own domain.

- Domain: `lab.local`
- OUs: `Staff` and `Leavers`
- Groups: `All Staff`, `Finance`, `HR`, `IT Support`, `Sales`
