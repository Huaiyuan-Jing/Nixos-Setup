# 09: ADRs

**What to build:** Two ADRs in the established format: one recording why the public repository was recreated without its commit history, and one recording the threat model scope — why hardening stops at network attackers and secret leakage, leaving local-privilege changes and kernel lockdown deliberately deferred.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [x] ADR for the public repository history recreation
- [x] ADR for the threat model scope (network attackers + secret leakage only)

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
