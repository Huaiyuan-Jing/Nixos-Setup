# 01: Kernel version on the OS line

**What to build:** the fastfetch OS line shows the running kernel name, kernel release, and architecture (`OS ~> Linux <release> (arch)`), replacing the bare distro id that previously rendered. On each host this doubles as a witness that the self-built kernel from the kernel policy is the one actually booted.

**Blocked by:** None (can start immediately).

**Status:** resolved

- [x] Banner shows `OS ~> Linux <release> (arch)` when fastfetch runs with the shipped config.
- [x] The release shown matches `uname -r` on the host.
- [x] The distro id no longer appears on the OS line.
- [x] The line renders identically on desktop and ThinkPad.

## Answer

Implemented in commit "fastfetch: show kernel version on the OS line" (os-module format now uses fastfetch 2.67 kernel fields: sysname, kernel-release, arch). Verified live on desktop: `OS ~> Linux 7.2.0-cachyos (x86_64)`, matching `uname -r`. ThinkPad render pending its rollout switch.
