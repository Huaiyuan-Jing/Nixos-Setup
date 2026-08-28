# NixOS Setup

Flake-based NixOS configuration for the HYJING machines (ThinkPad laptop + desktop PC), with a shared kernel policy and Syncthing-synced user data.

## New machine? One command

On a fresh NixOS install (LUKS + UEFI, user `hyjing`), run this to register the machine as a new host in this setup:

```bash
curl -fsSL https://codeberg.org/HYJING/Nixos-Setup/raw/branch/master/scripts/onboard-bootstrap.sh | bash
```

The wizard walks you through: SSH key → Codeberg → clone → hostname → hardware config → SecureBoot → tailscale → syncthing → mesh registration → jj commit + push → build & boot. Afterwards run `scripts/security-wizard.sh` for secrets (pass, PGP, Syncthing GUI password).

## Overview

- **Hosts**: `hosts/<name>/` — one directory per machine (hardware config + role-specific options)
- **Mesh**: `modules/mesh/mesh.json` — single declaration of per-host tailnet IPs, Syncthing ids, and service ports; the flake and all checks derive from it
- **Kernel**: cached prebuilt cachyos variants per host (znver4 on desktop, generic LTO on ThinkPad)
- **Sync**: Documents, Code, Config, CalibreLib synced between hosts via Syncthing
