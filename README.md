# Windows AD + Entra ID + Intune home lab

A home lab I built in December 2026 to manage the same Windows settings two ways: Group Policy on a domain-joined client, and Intune on an Entra-joined client. Both use the same synced users. I then tied the two together with Conditional Access.

## What's in it

| VM | Role |
|---|---|
| DC01 | Windows Server 2025. AD DS, DNS, DHCP, Entra Cloud Sync agent (gMSA) |
| CL01 | Windows 11, domain-joined, managed by five GPOs |
| CL02 | Windows 11, Microsoft Entra joined, auto-enrolled in Intune |

- Domain `ad.davidlab.internal`, 20 fictional users in four department groups, created from a CSV with PowerShell.
- Entra Cloud Sync with password hash sync, scoped to one OU and tested with provision-on-demand before enabling.
- Intune policies that mirror each GPO: screen lock, firewall, update deferral, S: drive map, 7-Zip install.
- A compliance policy, then a Conditional Access policy that blocks Microsoft 365 from any device that isn't compliant.
- Hosted on VMware Workstation on a single PC, with an isolated NAT network and DC01 serving DHCP.

## Results

- All five GPO settings verified on CL02 through Intune. The lock timeout ended up in the same registry value GPO uses.
- CL02 compliant. 7-Zip installed in about 8 minutes with no restart. S: mapped in about 15 minutes.
- Conditional Access: an unmanaged browser gets "You can't get there from here", and CL02 keeps working. Tested in report-only mode first. [Screenshot](evidence/ca001-blocked-unmanaged-device.png)

## Things I found along the way

- **Hello PIN vs password for on-prem shares.** An Entra-joined device reached the on-prem file share with Kerberos SSO after a password sign-in, but got access denied after a PIN sign-in. Without Windows Hello for Business cloud Kerberos trust, a PIN sign-in gets no on-prem TGT. I confirmed it with `klist` and `net view`.
- **Wrong licence SKU.** Intune Plan 1 *Device* is for userless devices and doesn't cover a user-joined PC. Automatic enrolment also needs Entra ID P1. A Microsoft 365 E3 trial covered both.
- **Enrolment isn't retroactive.** A device that joined Entra before the MDM user scope was set had to disconnect and rejoin before it would enrol.
- **Firewall verification.** Windows Security shows no "managed by your organization" banner for Intune firewall policy, even though it does for GPO. The proof is the MDM firewall store in the registry.
- **Security defaults block Conditional Access.** You can't enable a CA policy while security defaults are on. I created a replacement admin MFA policy before turning them off, so admins were never left without MFA.

The full side-by-side comparison is in [docs/gpo-vs-intune.md](docs/gpo-vs-intune.md).

## Scripts

All PowerShell scripts use error handling and support `-WhatIf` wherever they change something.

| Script | Purpose |
|---|---|
| [New-LabUsers.ps1](scripts/New-LabUsers.ps1) | Creates users from [lab-users.csv](scripts/lab-users.csv) and adds them to department groups. Idempotent, and prompts for the password instead of storing it |
| [Set-LabUpn.ps1](scripts/Set-LabUpn.ps1) | Adds a routable UPN suffix to the forest and moves users onto it before sync |
| [Map-LabShare.ps1](scripts/Map-LabShare.ps1) | Intune platform script that maps S: in user context. Idempotent, because platform scripts run only once |

## Next

- Windows Hello for Business cloud Kerberos trust, so PIN sign-ins get SSO to on-prem shares
- Jamf and macOS
