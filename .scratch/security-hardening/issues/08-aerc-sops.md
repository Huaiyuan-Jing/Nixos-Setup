# 08: aerc module + managed Posteo secret

**What to build:** The aerc configuration returns to the repo as a module on both hosts, with the Posteo credentials stored as a managed secret via sops-nix. The repository holds only the encrypted blob; the rendered accounts file gets the decrypted password at activation. Wizard sections cover adding the second host's age key and filling in the real app password.

**Blocked by:** 01 (sops-nix scaffolding + flake checks seam), 02 (credential rotation wizard)

**Status:** wontfix

- [x] aerc module added to both hosts' home configuration
- [x] sops secret wired to the rendered accounts file
- [x] .sops.yaml creation rules committed with this host's age public key and a documented step for the second host's key
- [x] Encrypted secret file committed (placeholder until the wizard fills the rotated app password)
- [x] Wizard section: add second host's key, re-encrypt, edit the secret with the real app password
- [x] Check file asserts the aerc module structure for both hosts; `nix flake check --no-build` passes

## Comments

Reopened after review: the user no longer uses aerc. The aerc modules, the encrypted secret, the sops-nix scaffolding (flake input, sops config, .sops.yaml), the sops wizard stages, and check 08 were all removed. `pass` remains the only secret store. Re-open sops-nix only if a system-level secret reappears.

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
