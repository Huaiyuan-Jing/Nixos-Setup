# 01: sops-nix scaffolding + flake checks seam

**What to build:** sops-nix wired into the flake and enabled on both hosts with per-host age keys (generated on first activation if missing), plus a checks directory where each later ticket drops its own assertion file and the flake auto-registers it — no shared file to touch. `nix flake check --no-build` evaluates both hosts green.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [x] sops-nix input added to the flake with nixpkgs following, module included in both host configurations
- [x] Both hosts configure sops with a per-host age key file and generation-on-first-activation
- [x] Flake checks auto-register assertion files from a dedicated directory
- [x] Smoke check proves both host configs evaluate
- [x] Flake lock updated; `nix flake check --no-build` passes

## Comments

The sops-nix half of this ticket was reversed after implementation: the user no longer uses aerc, the only managed secret, so the sops input, module, `.sops.yaml`, and the secret directory were removed. The flake checks seam (the other half of this ticket) remains and carries all security assertions.

## Comments

Implemented 2026-08-22; verified by `nix flake check --no-build` (checks bite-tested red/green). See jj commits on this branch.
