# 03: AGENTS.md update

**What to build:** The repo guide is updated so the Syncthing pairing module is the documented place where the folder set, GUI hardening, and peer ids live, and stale claims about where the Syncthing declaration lives are removed. The "Syncthing config is unsynchronized" limitation is kept accurate (runtime GUI credentials and per-host runtime config remain outside git).

**Blocked by:** 01 (pairing module with peer interface), 02 (pairing check)

**Status:** ready-for-agent

- [ ] Pairing module documented as the single home of folders, GUI loopback, and peer ids
- [ ] Stale text about the previous per-host declaration removed
- [ ] Runtime-config limitation (unsynchronized GUI credentials/config dir) stays accurate

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
