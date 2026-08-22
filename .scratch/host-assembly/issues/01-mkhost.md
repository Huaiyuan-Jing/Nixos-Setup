# 01: mkHost + home-manager wiring

**What to build:** A host-assembly function replaces the duplicated assembly in the flake. Its interface is the host name, the host's extra modules, and the host's home configuration import; its implementation assembles the system configuration with the chaotic overlay, the boot shim module, the shared system module, and the home-manager wiring (global packages, user packages, extra special args, backup file extension). Both host outputs evaluate to the same configurations as today: every existing check stays green.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Assembly function exists with interface: host name + extra modules + home import
- [ ] Both host configurations are data blocks using the function
- [ ] Home-manager wiring declared once, identical settings as today
- [ ] Existing checks all stay green for both hosts (`nix flake check --no-build`)
- [ ] Check auto-registration untouched

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
