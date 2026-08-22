# 02: Credential rotation wizard

**What to build:** An interactive bash wizard that walks the user through the human-only steps in a safe order: changing the Posteo password, creating a fresh Posteo app password, revoking the exposed Gmail app password, revoking the two exposed PGP keys, generating the shared identity keypair, and storing its revocation certificate. The wizard must never write secret material into the repository.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [x] Wizard script exists and is executable
- [x] Rotation steps covered: Posteo password + app password, Gmail app-password revocation, old PGP key revocation
- [x] Identity keypair generation step included, with revocation certificate storage
- [x] No secret material is written to any path inside the repository

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
