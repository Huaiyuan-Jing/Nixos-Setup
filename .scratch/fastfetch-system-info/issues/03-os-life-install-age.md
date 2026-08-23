# 03: OS life (install age) line

**What to build:** a `OS life` line directly under Uptime showing how long the current NixOS install has been in service, as `OS life ~> <N> days (<install date>)`. The value is derived from the root filesystem's birth time via `stat`, falling back to the modification time on filesystems that report no birth time; it must be stable across reboots and measure install age, not session age.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Banner shows `OS life ~> <N> days (<YYYY-MM-DD>)` directly under the Uptime line.
- [ ] The shown date matches the root filesystem's birth date on desktop (btrfs).
- [ ] The line renders correctly on ThinkPad (xfs), confirming the birth-time path works there.
- [ ] The value is stable across reboots (does not reset).
- [ ] The fallback path (no birth time reported) produces a sensible value rather than an error.
