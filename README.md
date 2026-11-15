# NixOS Setup

Flake-based NixOS configuration for the HYJING machines (Framework laptop + desktop PC), with a shared kernel policy and Syncthing-synced user data.

## New machine? Run the onboarding runbook

On a fresh NixOS install (LUKS + UEFI, user `hyjing`), follow [`docs/runbooks/onboarding.md`](docs/runbooks/onboarding.md): preflight → clone → hostname → hardware config → tailscale → Syncthing device id → mesh entry → host files → build. Per-host secrets (pass, PGP subkeys, Syncthing GUI password) are in [`docs/runbooks/security-rotation.md`](docs/runbooks/security-rotation.md).

## Overview

- **Hosts**: `hosts/<name>/` — one directory per machine (hardware config + role-specific options)
- **Mesh**: `modules/mesh/mesh.json` — single declaration of per-host tailnet IPs, Syncthing ids (+ external devices), and service ports; the flake and all checks derive from it
- **Kernel**: precompiled cachyos-lto from Chaotic's binary cache — Zen 4 for desktop's Ryzen 7 7800X3D, generic x86-64 for Framework's Core Ultra 5 325 and other hosts; see [`modules/kernel/README.md`](modules/kernel/README.md)
- **Shell**: Zsh managed by Home Manager, with Fish-compatible autosuggestions, syntax highlighting, completion, prefix history search, `zsh-abbr` abbreviations, a Starship prompt and zoxide `z`/`zi` directory jumping. Fish's former shortcuts and the `update` function live in [`modules/zsh/`](modules/zsh/); [ADR 0016](docs/adr/0016-zsh-replaces-fish.md) records the migration.
- **OpenCode 2**: `opencode` is the only OpenCode CLI, installed through Home Manager from **nixpkgs** as a from-source v2 build (minimal generated config; skills synced from pinned flake inputs). The third-party `llm-agents`/`opencode2` package was removed: its persistent PTY daemon is a dynamically linked glibc binary that cannot exec on NixOS, so every shell fell back to a fresh non-PTY shell. nixpkgs' build allocates real PTYs (pinned by check 17's `/api/pty` probe); zsh binds `opencode` and `oc` with `TERM=xterm-256color`. Models/auth are per-host opencode-native — run `opencode auth login` (ChatGPT/Codex subscription first). The local model-routing proxy was removed (ADR 0008). See [`modules/opencode/README.md`](modules/opencode/README.md) for updates and verification.
- **Sync**: Documents and CalibreLib synced between every host and the TrueNAS via Syncthing (the `Code` folder is intentionally excluded)

## Temporary GTK2 compatibility

Lutris' upstream FHS game runtime still includes 64-bit and 32-bit GTK2.
`modules/system/common.nix` allows only the `gtk+` package's `broken` problem with
a warning; other broken packages remain blocked (check 36). GTK2 is scheduled
for removal before NixOS 27.05. Remove this exception and `checks/36-lutris-gtk2.nix`
once Lutris no longer needs GTK2; do not enable global `allowBroken`.

## Architecture

![NixOS 双机架构总览](docs/architecture/architecture.png)

Generated with [archify](https://github.com/tt-a1i/archify) from [`docs/architecture/architecture.json`](docs/architecture/architecture.json); the interactive and vector exports can be regenerated from that JSON on demand. The graph shows the always-on mesh; the on-demand school VPN (outbound OpenConnect on both hosts) appears in the exposure card.
