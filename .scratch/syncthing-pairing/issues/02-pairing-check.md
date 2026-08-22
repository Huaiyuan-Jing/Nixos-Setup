# 02: Pairing check

**What to build:** A new flake check verifies the pairing end-to-end: both hosts' computed folder maps are identical, each host has exactly one peer device with the declared id, and the GUI stays loopback-bound. It absorbs the assertion currently in the Syncthing GUI check, which is removed or folded in so the two checks stop overlapping. `nix flake check --no-build` passes for both hosts.

**Blocked by:** 01 (pairing module with peer interface)

**Status:** ready-for-agent

- [ ] Check asserts both hosts' computed folder maps are identical
- [ ] Check asserts each host has exactly one peer device with the declared id
- [ ] Check asserts the GUI loopback binding on both hosts (absorbing the old GUI check)
- [ ] The absorbed Syncthing GUI check no longer exists as a separate check
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
