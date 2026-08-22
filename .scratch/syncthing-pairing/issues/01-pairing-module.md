# 01: Pairing module with peer interface

**What to build:** One Syncthing pairing module owns the four shared folders, their ids and paths, the GUI loopback binding, and the user/group/dataDir plumbing. Its interface is a single peer-option (name + id). Both host configurations import it and declare only their peer (ThinkPad → Desktop peer, desktop → Laptop peer, using the existing ids). The computed Syncthing settings on both hosts are byte-identical to today: `nix flake check --no-build` stays green, including the existing Syncthing GUI check.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Pairing module exists with a peer-option interface (name + id) and sets the full Syncthing declaration
- [ ] Both host configurations consume the module, each declaring only its own peer with the existing device ids
- [ ] The four folders, ids, paths, ignorePerms, GUI loopback address, and openDefaultPorts behavior are unchanged
- [ ] No secrets added; GUI password remains in pass
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
