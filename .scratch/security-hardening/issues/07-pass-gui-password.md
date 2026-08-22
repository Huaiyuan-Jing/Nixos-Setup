# 07: pass setup + GUI password

**What to build:** The password-store is enabled for the user on both hosts, and the wizard gains a section covering pass initialization with the identity keypair, setting a strong Syncthing GUI password, and recording it in pass.

**Blocked by:** 02 (credential rotation wizard)

**Status:** ready-for-agent

- [x] password-store enabled in the shared home configuration
- [x] Wizard section: pass init against the identity keypair on each host
- [x] Wizard section: set strong Syncthing GUI password and store it in pass

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
