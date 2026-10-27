# Fastfetch

`fastfetch.nix` installs Fastfetch and deploys `config.jsonc` on both hosts.
The configuration owns the built-in `nixos` logo with its original multicolor
palette; Zsh starts plain `fastfetch`
so interactive startup and manual invocation use the same theme.

The layout uses a magenta/cyan title, three tree-style icon groups (green for
the OS, blue for hardware/network, yellow for the desktop), usage bars and a
two-row terminal palette. It has no bottom banner, public-IP request or custom
shell command. Both integrated and discrete GPUs are visible. Desktop modules
that cannot be detected in the current session are omitted by Fastfetch.
The icons use the shared JetBrainsMono Nerd Font.

Preview without rebuilding:

```bash
fastfetch --config ~/Nixos-Setup/modules/fastfetch/config.jsonc
```

Validate and deploy on the target host:

```bash
nix build .#checks.x86_64-linux.35-fastfetch --no-link
nix flake check --no-build
sudo nixos-rebuild switch --flake ".#$(hostname)"
```

Check 35 verifies both hosts' configuration/package wiring, the logo, grouped
keys and usage bars, and renders sandbox-safe modules with the locked Fastfetch.
Native options and format variables follow the
[Fastfetch 2.70.0 schema](https://github.com/fastfetch-cli/fastfetch/blob/2.70.0/doc/json_schema.json)
and the upstream
[tree-style key example](https://github.com/fastfetch-cli/fastfetch/blob/2.70.0/presets/examples/6.jsonc).
