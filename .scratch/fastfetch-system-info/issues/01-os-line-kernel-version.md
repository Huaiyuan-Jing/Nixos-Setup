# 01: Kernel version on the OS line

**What to build:** the fastfetch OS line shows the running kernel name, kernel release, and architecture (`OS ~> Linux <release> (arch)`), replacing the bare distro id that previously rendered. On each host this doubles as a witness that the self-built kernel from the kernel policy is the one actually booted.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Banner shows `OS ~> Linux <release> (arch)` when fastfetch runs with the shipped config.
- [ ] The release shown matches `uname -r` on the host.
- [ ] The distro id no longer appears on the OS line.
- [ ] The line renders identically on desktop and ThinkPad.
