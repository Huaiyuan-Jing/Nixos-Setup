# 03: AGENTS.md update

**What to build:** The repo guide points at the security-intent module as the place where network exposure is declared and changed, and the firewall check description is updated to match the declared-table comparison.

**Blocked by:** 01 (intent module + consuming config), 02 (check rework)

**Status:** ready-for-agent

- [ ] Network-exposure documentation points at the intent module
- [ ] Firewall check description matches the declared-table comparison
- [ ] No stale claims about hand-maintained expected values remain

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
