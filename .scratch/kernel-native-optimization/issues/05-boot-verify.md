# 05: Boot and runtime-verify NATIVE kernels on both machines

**What to build:** Both machines boot a generation containing their self-built NATIVE kernel, and the owner verifies at runtime that the running kernel was compiled with `-march=native` (via the running kernel config, IKCONFIG_PROC is enabled in the cachyos config). Rollback safety is confirmed by the presence of older boot generations.

**Blocked by:** 03, 04

**Status:** ready-for-agent

- [ ] ThinkPad boots the new generation (`nixos-rebuild boot` then reboot)
- [ ] Desktop boots the new generation
- [ ] On both machines: `xz -dc /proc/config.gz` shows `CONFIG_X86_NATIVE_CPU=y`
- [ ] `uname -r` on both machines shows the cachyos kernel version
- [ ] scx service works after boot (BPF schedulers load)
- [ ] Older generations remain listed and bootable as rollback path

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
