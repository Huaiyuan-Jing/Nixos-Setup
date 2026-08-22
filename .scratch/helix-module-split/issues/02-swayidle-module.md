# 02: Swayidle module

**What to build:** The swayidle lock/display configuration moves into its own per-service module; the lock command keeps deriving from the noctalia package and the display command from niri. The common home module imports it. The evaluated home-manager configuration of both hosts is identical to today.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Swayidle configuration lives in a per-service module
- [ ] Lock command still derives from the noctalia package; display command from niri
- [ ] Common home module imports the new module and no longer contains the idle config
- [ ] Evaluated home-manager configuration of both hosts unchanged
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
