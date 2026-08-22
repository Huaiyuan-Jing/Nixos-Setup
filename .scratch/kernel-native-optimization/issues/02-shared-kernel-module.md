# 02: Switch both hosts to NATIVE cachyos-lto via one shared kernel module

**What to build:** A single dedicated kernel module that sets `boot.kernelPackages` for both machines to the cachyos-lto kernel rebuilt through `cachyOverride` with the processor-opt set to NATIVE (`-march=native`), an empty structured config so the stock generic-CPU pin cannot override the march, and the unneeded-module-packages skipper so zfs/lkrg/drbd/system76/perf are not compiled. The hostname-based kernel selection in the shared system config is removed. The agent guide's structure section reflects the new module. Fast evaluation checks pass for both hosts.

**Blocked by:** None (can start immediately).

**Status:** resolved

- [x] One shared kernel module drives both hosts; the hostname if/else is gone from the shared system config
- [x] The build-vars set is read from the pinned chaotic flake input, with `_processor_opt = "NATIVE"` applied
- [x] The structured config passed to the build is a minimal MODULES/RUST set supplied by a committed file (empty breaks the kernel's module output; the stock file overrides the march)
- [x] Unneeded module packages are skipped via the same pattern the shipped znver4 variant uses
- [x] Debug info (incl. BTF) stays enabled so scx/BPF keeps working
- [x] `nix eval` shows `mArch = "NATIVE"` in the kernel's cachy build config for both hosts
- [x] Evaluation of both NixOS configurations succeeds (`nix flake check` or equivalent)

## Comments

Done in working tree: `modules/kernel/kernel.nix` + `modules/kernel/empty-config.nix`, common system config imports the module and drops the hostname if/else plus the unused `inputs` arg. Verified: `mArch = "NATIVE"` for both hosts, kernel name `linux-x86_64-unknown-linux-gnu-7.2.0`, `nix flake check --no-build` passes for thinkpad and desktop. Eval-check commands documented in AGENTS.md under "Kernel deployment".

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
