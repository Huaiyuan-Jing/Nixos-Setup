# NixOS Setup

Shared NixOS and Home Manager configuration for a Framework laptop and desktop.
For a fresh installation, start with [onboarding](docs/runbooks/onboarding.md).

## Apply a change

From `~/Nixos-Setup` on each target host:

```sh
jj status
nix flake check --no-build
sudo nixos-rebuild switch --flake ".#$(hostname)"
```

After the first activation, open a new Zsh and use `switch` in place of the
last command. It snapshots local files through `jj`, uses the locked inputs,
and skips building and sudo when both the running system and boot profile
already match. A pending activation forces a retry. `update --preview`
estimates local downloads and builds without switching.

`jj status` snapshots new files so the Git-backed flake can see them. For
kernel changes, check [cache availability and boot recovery](docs/runbooks/boot.md)
before switching. Reboot to load a new kernel or initrd.

The Zsh `update` function also fetches, rebases and updates dependencies. It
switches **this host only**, then publishes the lockfile on success. After a
lock update, check both hosts with `nix flake check --no-build`. `update --last`,
`--history` and `--diff` inspect reports without updating. See `update --help`.

On AC power, `nixos-prepare.timer` starts a daily background build. Run
`update --prepare` to queue it manually; inspect it with
`journalctl --user -u nixos-prepare.service`. It clones public `master` into
a temporary directory, updates inputs anonymously, checks both hosts and
builds this host only. It never switches or publishes. The latest successful
build is pinned by `~/.cache/nixos-setup/prepared-$(hostname)`. Foreground
`update` still syncs and resolves current inputs: Nix reuses matching store
paths even when the checkout differs. If the anonymous GitHub quota is
exhausted, run `update` as usual with the token from `pass`.

## Operational notes

- [Credentials and campus Wi-Fi](docs/runbooks/security-rotation.md) · [Desktop GPU and LocalLLM](docs/runbooks/desktop-gpu.md) · [OpenCode](modules/opencode/README.md) · [Design decisions](docs/adr/README.md)
- Niri reads the checkout live. Keep `modules/niri/niri/cfg/layout.kdl`
  local to each host. Run `niri validate` and inspect `niri msg outputs`.
- Fastfetch reads `modules/fastfetch/config.jsonc` on each invocation. Restore
  live files from version control rather than rolling back a system generation.
- For project language tools, enter the devShell **before** launching `nvim`.
  A file-manager launch inherits the graphical session instead. Check `:ProjectTools`.
  The editor is adapted from [wverac/nixvim](https://github.com/wverac/nixvim/tree/6f5f98ff07b19ab09657a530f992b3ccc989b5af).
- On Framework, save EQ edits as a new preset and measure the loaded chain with
  `scripts/easyeffects-measure.py`. Aim for roughly 0 dB or more at 0.5–3 kHz.
  Confirm `easyeffects -a output` changes to `Flat` on headphones.

## Focused checks

```sh
nix eval --impure --file tests/network/ssh-ports.nix
nix eval --impure --file tests/easyeffects/framework-presets.nix
bash tests/syncthing/pairing.sh
zsh -f tests/zsh/update.zsh
zsh -f tests/zsh/update-helpers.zsh
python3 -B tests/zsh/update-report.py
node --test modules/opencode/{usage,opendesign}/*.test.mjs
```
