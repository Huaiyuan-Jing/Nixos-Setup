# 02: Boot block into shared assembly

**What to build:** The identical SecureBoot boot block (lanzaboote shim, sbctl bundle path, generation limit, disabled upstream bootloader) is folded into the shared assembly so it is declared once; the per-host LUKS device mapping stays per host. A build dry-run on at least one host verifies the bootloader configuration is unchanged.

**Blocked by:** 01 (mkHost + home-manager wiring)

**Status:** ready-for-agent

- [ ] SecureBoot boot block declared once in the assembly
- [ ] Per-host LUKS device mapping remains in each host file
- [ ] Boot-relevant computed options unchanged on both hosts
- [ ] `nix flake check --no-build` green; build dry-run on one host passes

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (check 09 force-evaluates the toplevel drv). Note: no privileged dry-run was performed — run `sudo nixos-rebuild dry-run --flake .#<host>` on a target host before switching.
