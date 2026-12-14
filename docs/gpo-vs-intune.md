# GPO vs Intune: the same five settings, two ways

Lab: DC01 (Windows Server 2025, `ad.davidlab.internal`), CL01 (Windows 11, domain-joined, GPO), CL02 (Windows 11, Microsoft Entra joined, Intune). Users synced from AD with Entra Cloud Sync (password hash sync). Test user `aoife.brennan`, a standard user on both clients.

## Side by side

| Setting | GPO (CL01) | Intune (CL02) | Applied | Verified with |
|---|---|---|---|---|
| Lock after 15 min idle | `LAB-Lock-15min`, `Set-GPRegistryValue` on `InactivityTimeoutSecs` = 900 | `INT-Lock-15min`, Settings catalog > Local Policies Security Options > Interactive Logon Machine Inactivity Limit = 900 | GPO: next refresh or `gpupdate`. Intune: next check-in after a manual sync | Same key on both: `HKLM\...\Policies\System\InactivityTimeoutSecs` = 900. Intune also records the winning provider under `PolicyManager\current\device\LocalPoliciesSecurityOptions` |
| Firewall on, all profiles | `LAB-Firewall-On`, `Set-NetFirewallProfile -PolicyStore` | `INT-Firewall-On`, Endpoint security > Firewall | As above | GPO: `Get-NetFirewallProfile` plus the managed-by-organisation banner. Intune: policy Succeeded, and the MDM firewall store `...\FirewallPolicy\Mdm\{Domain,Standard,Public}Profile` has `EnableFirewall` = 1. Windows Security showed **no** managed banner, so the banner doesn't prove anything for MDM |
| Defer quality updates 7 days | `LAB-Defer-QualityUpdates-7d`, registry values under `Policies\...\WindowsUpdate` | `INT-Defer-QualityUpdates-7d`, update ring (quality 7, feature 0) | As above | GPO: registry. Intune: `PolicyManager\current\device\Update\DeferQualityUpdatesPeriodInDays` = 7 |
| S: to `\\DC01\LabShare` | `LAB-Map-S-Drive`, Group Policy Preferences drive map (user) | `INT-Map-S-Drive`, PowerShell platform script in user context, assigned to a user group | GPO: every logon. Intune: about 15 minutes after upload, runs once | `Get-SmbMapping` shows S: OK |
| 7-Zip 26.06 x64 | `LAB-Install-7Zip`, assigned MSI from a UNC share | Win32 app (`.intunewin` wrapping the same hash-checked MSI), Required, System context, MSI product-code detection | GPO: at the next restart. Intune: about 8 minutes, no restart | `Get-Package '7-Zip*'` |
| Compliance (firewall, TPM, Secure Boot, code integrity) | No equivalent | `INT-Compliance-Baseline` | First evaluation showed Error, then Compliant at the next check-in (11:53, 14 Dec) | Intune > Devices > CL02 > Device compliance: default policy and `INT-Compliance-Baseline` both Compliant |

## What was different in practice

- **Delivery model.** GPO is pulled from the DC over the LAN and needs line of sight to a domain controller. Intune is pulled from the cloud at check-in and works anywhere with internet. Neither is instant. For testing, `gpupdate /force` and a manual Intune sync play the same role.
- **Under the hood it's the same Windows.** The lock setting ended up in the same registry value whichever tool set it. The Settings catalog is a front end for policy CSPs, much as GPMC is a front end for registry-based policy.
- **Software install.** GPO needed only the MSI on a share and installed it at startup. Intune needed a packaging step (`IntuneWinAppUtil`) but installed live, with requirement and detection rules, and it reports success per device.
- **Drive maps have no native Intune setting.** GPO Preferences re-apply at every logon. An Intune platform script runs once, so the script has to be idempotent and create a persistent mapping. Proactive remediations or a scheduled task are the options if it has to self-heal.
- **Targeting.** GPO targets OUs, with security filtering. Intune targets Entra groups. Device settings went to a device group and the drive map to a user group, which mirrors Computer vs User Configuration.
- **Reporting.** GPO needs `gpresult` on each machine. Intune shows per-device and per-policy status centrally.

## Finding: reaching on-prem shares from an Entra-joined device

CL02 is cloud-only joined, but it could still reach `\\DC01` with Kerberos SSO, with one condition:

- Signed in with a **Windows Hello PIN**: `net view \\DC01` returns System error 5 (access denied) and there is no on-prem ticket (`OnPremTgt : NO`).
- Signed in with a **password**: `klist` shows `krbtgt/AD.DAVIDLAB.INTERNAL` and `cifs/DC01` tickets (AES-256) issued by DC01, and the shares list without a prompt.
- Cause: on-prem Kerberos from a Hello sign-in needs Windows Hello for Business **cloud Kerberos trust**, which this lab doesn't configure. A password sign-in gives Windows what it needs to request a TGT from DC01 directly.
- Production fix: configure cloud Kerberos trust (an AzureADKerberos object in AD, plus an Intune setting), so passwordless users keep SSO to file shares.

## Extension: Conditional Access on device compliance

Compliance only matters if something enforces it. `CA001-Require-Compliant-Device-M365` closes that loop.

- **Prep:** the tenant had security defaults on, and an enabled CA policy can't be created while they are (the portal returned a generic "unexpected error"). Fix: create the admin MFA template policy in report-only, disable security defaults, then turn the MFA policy on, so admins are never left without MFA.
- **Policy:** users `SG-Intune-MDM-Users`, excluding the break-glass `labadmin`; resource Office 365; grant requires a compliant device. It ran in report-only first.
- **Report-only results:** host Chrome (unmanaged, Compliant No) gave *Report-only: Failure*. CL02 Edge (Compliant Yes, Managed Yes, Entra joined) gave Success. Both machines show the same public IP through VMware NAT, so Device info was the only way to tell them apart.
- **Enforced:** the host gets "You can't get there from here" (device must meet the compliance policy; for Chrome, use Edge or the Windows Accounts extension). CL02 keeps working. Evidence: [evidence/ca001-blocked-unmanaged-device.png](../evidence/ca001-blocked-unmanaged-device.png).
- Edge passes device identity natively. Chrome needs the extension, which is why the block page mentions it.

## Licensing lessons

- The first trial tried was **Intune Plan 1 Device**, which is device-only and meant for userless devices. It can't cover a user-joined device, and it doesn't include Entra ID P1, which automatic MDM enrolment needs. **Microsoft 365 E3** (Intune Plan 1 + Entra ID P1) was the right SKU.
- Trial sign-up failed twice with error 43881 (order verification). Switching to a different payment card cleared it with no support ticket.
- A device that joins Entra before the MDM user scope is set doesn't enrol retroactively. CL02 had to be disconnected and rejoined.
