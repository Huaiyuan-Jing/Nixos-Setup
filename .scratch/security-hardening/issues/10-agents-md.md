# 10: AGENTS.md rewrite + layout.kdl untrack

**What to build:** AGENTS.md is rewritten to describe the new security posture (allowlist, tailnet-only services, sshd, sops-nix, pass, aerc, wizard) and to fix the documented drift: the KV cache type, the GPG description, and the layout file's tracked status. The machine-specific layout file is untracked and gitignored as originally intended.

**Blocked by:** 03, 04, 05, 06, 08

**Status:** ready-for-agent

- [x] AGENTS.md security posture section rewritten
- [x] Doc drift fixed: KV cache type q4_0, GPG description, layout file status
- [x] layout.kdl removed from tracking and added to the ignore file

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
