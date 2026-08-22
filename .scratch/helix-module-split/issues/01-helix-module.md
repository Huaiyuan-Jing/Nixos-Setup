# 01: Helix module

**What to build:** The helix editor configuration (theme, keymaps, language list, language-server settings, formatters, grammar source) moves verbatim into its own per-service module following the fish/kitty/niri/gpg pattern. The common home module imports it and drops the inline block. The evaluated home-manager configuration of both hosts is identical to today; helix stays the default editor.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Helix configuration lives in a per-service module, moved verbatim
- [ ] Common home module imports the new module and no longer contains the editor config
- [ ] Evaluated home-manager configuration of both hosts unchanged
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
