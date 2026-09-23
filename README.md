# NixOS Setup

Flake-based NixOS configuration for the HYJING machines (Framework laptop + desktop PC), with a shared kernel policy and Syncthing-synced user data.

## New machine? One command

On a fresh NixOS install (LUKS + UEFI, user `hyjing`), run this to register the machine as a new host in this setup:

```bash
curl -fsSL https://codeberg.org/HYJING/Nixos-Setup/raw/branch/master/scripts/onboard-bootstrap.sh | bash
```

The wizard clones/updates the repo and wires up the local host: hostname → hardware config → tailscale (tailnet IP) → syncthing device id → mesh registration → host files. It stops there — no key generation, SecureBoot, push or build. When ready, `sudo nixos-rebuild boot --flake .#<host>`, then run `scripts/security-wizard.sh` for secrets (pass, PGP, Syncthing GUI password).

## Overview

- **Hosts**: `hosts/<name>/` — one directory per machine (hardware config + role-specific options)
- **Mesh**: `modules/mesh/mesh.json` — single declaration of per-host tailnet IPs, Syncthing ids (+ external devices), and service ports; the flake and all checks derive from it
- **Kernel**: self-built NATIVE cachyos-lto per host
- **OpenCode**: installed declaratively as a single default agent (minimal generated config; skills synced from pinned flake inputs). Models/auth are per-host opencode-native — run `opencode auth login` (ChatGPT/Codex subscription first). The local model-routing proxy was removed (ADR 0008).
- **Sync**: Documents, Code, CalibreLib synced between every host and the TrueNAS via Syncthing

## Architecture

![NixOS 双机架构总览](docs/architecture/architecture.png)

Generated with [archify](https://github.com/tt-a1i/archify) from [`docs/architecture/architecture.json`](docs/architecture/architecture.json): interactive version with pan/zoom, search and theme switching in [`docs/architecture/architecture.html`](docs/architecture/architecture.html), vector source in [`docs/architecture/architecture.svg`](docs/architecture/architecture.svg). The graph shows the always-on mesh; the on-demand school VPN (outbound OpenConnect on both hosts) is covered by the interactive version's exposure card.
