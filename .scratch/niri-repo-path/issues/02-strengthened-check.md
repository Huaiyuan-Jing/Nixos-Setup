# 02: Strengthened check

**What to build:** The niri check is strengthened from "the config entry exists" to asserting the resolved source is outside the store and equals the declared repo path, so an accidental store copy or a host/module drift trips evaluation. The known limitation — untracked files are invisible at eval — is recorded in the check's message and the repo guide rather than worked around.

**Blocked by:** 01 (repoPath option)

**Status:** ready-for-agent

- [ ] Check asserts the source is not a store path
- [ ] Check asserts the source equals the declared repo path
- [ ] Limitation (untracked files invisible at eval) recorded in the check and the repo guide
- [ ] `nix flake check --no-build` passes for both hosts

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
