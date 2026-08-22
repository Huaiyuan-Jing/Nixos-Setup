# 01: repoPath option

**What to build:** The niri module gains a repo-path option for the out-of-store symlink, defaulting to the current repo location. Both hosts keep working with zero host edits. The out-of-store symlink implementation is preserved — it is load-bearing for the gitignored, Syncthing-synced layout file.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] niri module exposes a repo-path option with the current location as default
- [ ] Out-of-store symlink implementation unchanged
- [ ] No host file needs editing for current behavior
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
