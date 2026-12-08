# NixOS Setup

Flake-based NixOS configuration for the HYJING machines (Framework laptop + desktop PC), with a shared kernel policy and Syncthing-synced user data.

## New machine? Run the onboarding runbook

On a fresh NixOS install (LUKS + UEFI, user `hyjing`), follow [`docs/runbooks/onboarding.md`](docs/runbooks/onboarding.md): preflight → clone → hostname → hardware config → tailscale → Syncthing device id → mesh entry → host files → build. Per-host secrets (pass, PGP subkeys, Syncthing GUI password) are in [`docs/runbooks/security-rotation.md`](docs/runbooks/security-rotation.md).

## Overview

- **Hosts**: `hosts/<name>/` — one directory per machine (hardware config + role-specific options)
- **Mesh**: `modules/mesh/mesh.json` — single declaration of per-host tailnet IPs, Syncthing IDs (including external devices), and the shared SSH port. Syncthing keeps its default transfer/discovery ports and its loopback-only GUI; the shared exposure module owns the firewall allowances.
- **Kernel**: precompiled cachyos-lto from Chaotic's binary cache — Zen 4 for desktop's Ryzen 7 7800X3D, generic x86-64 for Framework's Core Ultra 5 325 and other hosts; see [`modules/kernel/README.md`](modules/kernel/README.md)
- **Shell**: Zsh managed by Home Manager, with Fish-compatible autosuggestions, syntax highlighting, completion, prefix history search, `zsh-abbr` abbreviations, a Starship prompt and zoxide `z`/`zi` directory jumping. Fish's former shortcuts and the `update` function live in [`modules/zsh/`](modules/zsh/); [ADR 0016](docs/adr/0016-zsh-replaces-fish.md) records the migration.
- **OpenCode 2**: `opencode` is the only OpenCode CLI, installed through Home Manager from **nixpkgs** as a from-source v2 build (minimal generated config; skills synced from pinned flake inputs). The third-party `llm-agents`/`opencode2` package was removed: its persistent PTY daemon is a dynamically linked glibc binary that cannot exec on NixOS, so every shell fell back to a fresh non-PTY shell. nixpkgs' build allocates real PTYs (`/api/pty` yields a child with its own session and controlling tty); zsh binds `opencode` and `oc` with `TERM=xterm-256color`. Models/auth are per-host opencode-native — run `opencode auth login` (ChatGPT/Codex subscription first). The local model-routing proxy was removed (ADR 0008). See [`modules/opencode/README.md`](modules/opencode/README.md) for updates and verification.
- **Sync**: Documents, Code and CalibreLib synced through Syncthing. Code is limited to the two Nix hosts plus the TrueNAS; build output is excluded by the declarative rules in `modules/syncthing/ignores.nix`, so switching machines does not upload `target/`, `.targets/` or `.direnv/`.

## Temporary GTK2 compatibility

Lutris' upstream FHS game runtime still includes 64-bit and 32-bit GTK2.
`modules/system/common.nix` allows only the `gtk+` package's `broken` problem with
a warning; other broken packages remain blocked. GTK2 is scheduled
for removal before NixOS 27.05. Drop this exception once Lutris no longer
needs GTK2; do not enable global `allowBroken`.

## Architecture

The diagram is rendered on demand with [archify](https://github.com/tt-a1i/archify) from
[`docs/architecture/architecture.json`](docs/architecture/architecture.json). No rendered
export is committed: the JSON is the single source, so the picture cannot drift from it.
The graph shows the always-on mesh; the on-demand school VPN (outbound OpenConnect on both
hosts) appears in the exposure card.
