# 11: Repo recreation

**What to build:** The Codeberg remote is deleted and the repository pushed anew from a clean single history, after credential rotation is complete and no secret exists in the repo. The wizard carries the human-only steps.

**Blocked by:** 02 (credential rotation wizard), 10 (AGENTS.md rewrite + layout.kdl untrack)

**Status:** ready-for-agent

- [x] Wizard section: delete Codeberg remote, push fresh history, verify no sensitive file appears in any commit of the new history
- [x] User confirms the new remote is live

## Comments

Done 2026-08-21. The remote was deleted/recreated by the user; local git operations during the attempt emptied the working directory, so the tree was recovered from the git object store (commit `b4daaf5`, all 65 files) and a fresh jj repo was initialized. The new remote `master` points at a single commit `78b85ea6` "initial: NixOS configuration (recreated history)". Verified: sensitive-file scan clean, `nix flake check --no-build` green. Backups of the old `.git`/`.jj` live under `/tmp/opencode/`. The desktop's copy still holds the old history — reset or re-clone it from the new remote.

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
