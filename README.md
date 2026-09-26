# NixOS Setup

Flake-based NixOS configuration for the HYJING machines (Framework laptop + desktop PC), with a shared kernel policy and Syncthing-synced user data.

## New machine? Run the onboarding runbook

On a fresh NixOS install (LUKS + UEFI, user `hyjing`), follow [`docs/runbooks/onboarding.md`](docs/runbooks/onboarding.md): preflight → clone → hostname → hardware config → tailscale → Syncthing device id → mesh entry → host files → build. Per-host secrets (pass, PGP subkeys, Syncthing GUI password) are in [`docs/runbooks/security-rotation.md`](docs/runbooks/security-rotation.md).

## Overview

- **Hosts**: `hosts/<name>/` — one directory per machine (hardware config + role-specific options)
- **Mesh**: `modules/mesh/mesh.json` — single declaration of per-host tailnet IPs, Syncthing ids (+ external devices), and service ports; the flake and all checks derive from it
- **Kernel**: self-built NATIVE cachyos-lto per host
- **OpenCode**: installed declaratively as a single default agent (minimal generated config; skills synced from pinned flake inputs). Models/auth are per-host opencode-native — run `opencode auth login` (ChatGPT/Codex subscription first). The local model-routing proxy was removed (ADR 0008).
- **Sync**: Documents, Code, CalibreLib synced between every host and the TrueNAS via Syncthing

## Architecture

![NixOS 双机架构总览](docs/architecture/architecture.png)

Generated with [archify](https://github.com/tt-a1i/archify) from [`docs/architecture/architecture.json`](docs/architecture/architecture.json): interactive version with pan/zoom, search and theme switching in [`docs/architecture/architecture.html`](docs/architecture/architecture.html), vector source in [`docs/architecture/architecture.svg`](docs/architecture/architecture.svg). The graph shows the always-on mesh; the on-demand school VPN (outbound OpenConnect on both hosts) is covered by the interactive version's exposure card.
