# Spec: fastfetch system-info lines

## Problem Statement

The fetch banner shown on login (`fastfetch`) is missing three pieces of information the user regularly wants at a glance: the running kernel version, the public-facing IP with its geo location (needed to confirm a VPN is actually routing traffic), and how long the current NixOS install has been in service. The kernel version is especially relevant on hosts running the self-built kernel policy, where "which kernel am I on" is a real operational question.

## Solution

Three display lines added to the shared fastfetch configuration:

- The OS line shows the kernel name, kernel release, and architecture (`Linux <release> (arch)`) instead of the bare distro id.
- A Public IP line under Local IP shows the public IPv4 address and its geo location (city, country), so a VPN toggle is visible in any banner run.
- An OS life line next to Uptime shows the install age in days with the install date (`N days (YYYY-MM-DD)`), derived from the root filesystem's birth time.

All three lines come from the single shared config shipped to both hosts, so behavior is identical on ThinkPad and desktop.

## User Stories

1. As a host user, I want the OS line to include the kernel name and release, so that I can see at a glance which kernel (including a self-built kernel from the kernel policy) is running.
2. As a host user, I want the architecture shown on the OS line, so that I can confirm the running kernel matches the expected target.
3. As a host user, I want the OS line to stop showing the redundant distro id, so that the line is short and the logo already carries the distro identity.
4. As a host user, I want my public IPv4 address shown in the banner, so that I can see my exit IP without visiting a website.
5. As a host user, I want the geo location of my public IP shown next to it, so that a VPN toggle is immediately visible when the exit point changes country or city.
6. As a host user, I want the Public IP line next to the Local IP line, so that all network identity lines are grouped.
7. As a host user, I want only IPv4 shown, so that the line stays short and IPv6 noise is avoided.
8. As a host user, I want the install age of the current NixOS install shown next to Uptime, so that I can tell how long this host's system has been in service.
9. As a host user, I want the install date shown as well as the elapsed days, so that the absolute date is recoverable.
10. As a host user, I want the OS life value to survive reboots and to be stable between runs, so that it measures install age, not session age.
11. As a host user, I want the OS life line to still render on filesystems without birth-time support, so that both hosts (btrfs and xfs roots) display the line.
12. As a host user, I want fastfetch to stay fast and not block startup on the network, so that the banner appears even when the public IP service is slow or unreachable.
13. As a host user, I want the same banner lines on both hosts, so that I can compare machines without learning two layouts.
14. As a host user, I want the changes to survive NixOS rebuilds, so that the banner is declared in the host configuration rather than edited by hand.
15. As a host user, I want each banner line to have a stable key label, so that grepping banner output in scripts is reliable.
16. As a host user, I want the banner to degrade gracefully when the public IP service is unreachable, so that no error text or wrong data is printed.

## Implementation Decisions

- The OS line renders kernel name, kernel release, and kernel arch from the os module's kernel fields (in fastfetch 2.67 the release is available as the kernel-release argument; the config previously used an older placeholder mapping that printed the distro id). The distro id is dropped.
- Public IP uses the publicip module defaults: IPv4 only, location from the built-in ip-api.com response (city, country). It makes one network request per banner run; the module handles failures gracefully by omitting the line.
- OS life has no native module; fastfetch's custom module cannot run shell commands (that is the separate command module). The line is a command module running: read the root filesystem birth time via `stat` (birth field, falling back to modification time when the filesystem reports none — xfs and btrfs both expose birth time), compute elapsed days by epoch-subtracting from now, and print `N days (YYYY-MM-DD)`. Depends only on coreutils (stat, date), always present.
- All three lines live in the single shared fastfetch config shipped to both hosts through home-manager, so one config change covers every host.
- Placement: Public IP directly under Local IP; OS life directly under Uptime; the OS line stays in its existing position.
- The kernel release shown doubles as a runtime witness for the kernel policy: the banner should show the self-built kernel version on each host.

## Testing Decisions

- A good test here is runtime verification of the banner output on each host: run fastfetch with the shipped config and assert the three lines render with the expected shapes (`OS ~> Linux <release> (arch)`, `Public IP ~> <v4> (<city>, <country>)`, `OS life ~> <N> days (<date>)`).
- No automated flake check is added: the repo's checks are evaluation-time (no builds), and the publicip line needs the network, which cannot run in the check sandbox.
- Verification happens per host after each host's switch, recorded in the rollout ticket's acceptance criteria.
- The OS life line is verified on both filesystems: desktop (btrfs, birth time confirmed) and ThinkPad (xfs — birth time expected but unverified until rollout).
- Prior art: no existing runtime-output tests in this repo; the closest pattern is the evaluation-time checks under `checks/`, which this feature deliberately does not extend.

## Out of Scope

- IPv6 display or location-independent IP display modes.
- Automated VPN testing or scripting around the Public IP line.
- Kernel version display in any tool other than fastfetch.
- Any change to the existing Uptime, Local IP, or Shell lines beyond placement of the new lines.
- Per-host customization of the banner (the config is deliberately shared).

## Further Notes

- The Public IP line discloses the host's public IP and approximate location in every banner; this is consistent with the threat model (network attackers and secret leakage are out of scope for a fetch banner) but worth remembering when sharing screenshots.
- The previous OS-line format had drifted from the installed fastfetch version's placeholder mapping; the new format is written against fastfetch 2.67 semantics and was verified live on the desktop before this spec was written.
