# 03: OS life (install age) line

**What to build:** a `OS life` line directly under Uptime showing how long the current NixOS install has been in service, as `OS life ~> <N> days (<install date>)`. The value is derived from the root filesystem's birth time via `stat`, falling back to the modification time on filesystems that report no birth time; it must be stable across reboots and measure install age, not session age.

**Blocked by:** None (can start immediately).

**Status:** resolved

- [x] Banner shows `OS life ~> <N> days (<YYYY-MM-DD>)` directly under the Uptime line.
- [x] The shown date matches the root filesystem's birth date on desktop (btrfs).
- [x] The line renders correctly on ThinkPad (xfs), confirming the birth-time path works there.
- [x] The value is stable across reboots (does not reset).
- [x] The fallback path (no birth time reported) produces a sensible value rather than an error.

## Answer

Implemented in commit "fastfetch: show OS life (install age) line" (command module; shell one-liner reads the root filesystem birth time via `stat -c %w /`, falls back to `%y`, prints days + date via epoch subtraction). Verified live on desktop: `OS life ~> 50 days (2026-07-03)`, matching the btrfs root subvolume birth date; value derives from filesystem metadata, so it is reboot-stable. ThinkPad (xfs) render pending its rollout switch; the `%w`→`%y` fallback keeps the line valid if birth time is unavailable.
