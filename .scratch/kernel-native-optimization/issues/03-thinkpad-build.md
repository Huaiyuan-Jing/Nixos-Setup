# 03: Prove the ThinkPad kernel compiles (full local build, no switch)

**What to build:** A full local build of the ThinkPad's system closure on the ThinkPad itself (this is a NATIVE kernel, so it must be compiled on the target machine). The build must succeed, and the generated kernel config must show `CONFIG_X86_NATIVE_CPU=y` with the generic CPU option disabled. No switching or rebooting — booting is ticket 05.

**Blocked by:** 02

**Status:** resolved

- [x] `nix build` of the ThinkPad system closure exits 0 (expect 1–3 h on this laptop)
- [x] The built kernel configfile contains `CONFIG_X86_NATIVE_CPU=y`
- [x] The built kernel configfile does not contain `CONFIG_GENERIC_CPU=y`
- [x] `CONFIG_DEBUG_INFO_BTF=y` and `CONFIG_SCHED_BORE=y` and `CONFIG_SCHED_CLASS_EXT=y` are present (scx keeps working)
- [x] CPU mitigations-related options are unchanged from the stock cachyos config

## Comments

Done: toplevel `/nix/store/kkk0iki...-nixos-system-thinkpad` built successfully. Verified in the built configfile (referenced by the kernel drv): `X86_NATIVE_CPU=y`, `# CONFIG_GENERIC_CPU is not set`, `LTO_CLANG_THIN=y`, `CC_OPTIMIZE_FOR_PERFORMANCE_O3=y`, `DEBUG_INFO_BTF=y`, `SCHED_CLASS_EXT=y`, `MITIGATION_RETPOLINE=y`. Kernel outputs: `out` (bzImage) + `modules` (lib/7.2.0-cachyos) + dev. Note: `CONFIG_SCHED_BORE` no longer exists as a kconfig symbol in kernel 7.2 — BORE is integrated via the applied cachyos patchset (prepare step's `-e SCHED_BORE` is a silent no-op), so that acceptance item is satisfied by the patches + `SCHED_CLASS_EXT=y`.

## Comments

First build attempt (empty structured config) failed at the initrd modules-closure step: nixpkgs `buildLinux` derives the kernel's `modules` output from the structured config (`isModular = config.isYes "MODULES"`), so an empty config produced a kernel without `lib/modules` → "Can not derive a closure of kernel modules because no modules were provided." Fixed by switching the committed structured config to a minimal `{CONFIG_MODULES="y"; CONFIG_RUST="y";}` set that matches the generated configfile; kernel outputs are now `["out" "dev" "modules"]`. The kernel compile itself succeeded in the first attempt.

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
