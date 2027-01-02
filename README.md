# NixOS Setup

Shared NixOS and Home Manager configuration for a Framework laptop and desktop.
For a fresh installation, start with [onboarding](docs/runbooks/onboarding.md).

## Apply a change

The live checkout defaults to `~/Nixos-Setup`. For a different location, set
`nixosRepoPath` in the host's `home.nix`. Niri, Fastfetch, VPN shortcuts, the
evaluation watcher and Zsh update commands follow that path.

From the checkout on each target host:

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
switches **this host only**, then publishes the lockfile on success. Before
activating a changed lock, it checks both hosts or reuses a matching, already
checked candidate. If local edits would be excluded from the lockfile commit,
it also checks both hosts with just the new lock on the parent revision.
`update --last`,
`--history` and `--diff` inspect reports without updating. `update helium`
refreshes one named input instead of all inputs. See `update --help`.

`update` fetches anonymously while checking the last successful full input
refresh. A clean checkout at the same commit can reuse that resolution for
one hour from the original lookup. This only skips dependency resolution:
the local target, system profile and pending activation are still checked.
`update --fresh` and named updates bypass the shortcut. Named updates never
renew it. A newer prepared lock takes precedence.

Sudo is requested only when a switch is needed, before the build; the GitHub
login check runs only for a pending lockfile publication. Unlike the original
preflight in ADR 0021, a cancelled sudo prompt can leave a synced checkout
and an updated, unpublished lock. Review `jj diff -- flake.lock` before retrying.

`nixos-warm.service` watches `.nix` and `.lock` edits, debounces for five
seconds, then asks Nix for the local derivation offline. It shares one
per-host derivation memo with the foreground command. The memo covers
Git-visible contents and executable bits except `README.md`, `docs/` and
`tests/`. Keep those paths and Git revision metadata out of system inputs;
if that changes, adjust `modules/zsh/evaluate.py` first. New files still
need a `jj status` snapshot. `update --activation` reads the latest completed
switch in this boot's journal; Home Manager overlaps the service phase.
Inspect recent stage durations with `update --timings` (last 15 of 100 runs). `store`
means the output already existed, `miss` means no local output was found,
`recent` means a foreground refresh was reused, and `candidate` / `verified`
indicate direct reuse before / after refreshing
inputs. `eval=hit` counts local memo hits, `eval=native` includes both
cold evaluation and Nix's own cache hits.

On AC power, `nixos-prepare.timer` checks every half hour with up to three
minutes of jitter. It defers when one-minute load exceeds 75% of available
CPU count. A disconnected host retries on the next tick. Run
`update --prepare` to queue it manually; inspect it with
`journalctl --user -u nixos-prepare.service`. With a recent candidate it checks
public `master` and moving input refs via `git ls-remote` before cloning.
Changed or uncertain refs, or a day since full resolution, trigger a temporary
clone and anonymous input update. For a new candidate it checks both hosts and
builds this host only. It never switches or publishes. The latest successful
build is pinned by `~/.cache/nixos-setup/prepared-$(hostname)`. The same
commit and resolved lock reuse the previous successful check and build.
After syncing, `update` can apply a candidate resolved less than **one hour**
ago to a clean checkout at that exact commit. `update --fresh` always
refreshes inputs. After a refresh an older build is usable only when host,
commit, sources and lock still match. Otherwise normal evaluation runs.
If the anonymous GitHub quota is exhausted, input resolution retries once
with the token from `pass` when available.
See [signed peer caching](docs/runbooks/peer-cache.md) to connect the hosts.

## Claude Ember appearance

Both hosts use Noctalia's local sunrise and sunset. Set the city or coordinates
in Noctalia → Location on each host and turn off the custom clock schedule.
Location and manual overrides stay local. After switching from the old fixed
theme, sign out and back in for the terminal environment, then run
`ember-theme auto` to replace any saved dark-only override.

Helium picks the light or dark Claude Ember pack when the browser starts.
Fully quit and reopen it to pick up a change; opening links in a running
session keeps its current colors. Existing Claude Ember profiles migrate
automatically. To opt in on a new Default profile, open Helium once, quit it
and run `helium-claude-ember`. Selecting another theme in Helium opts out.

- `Mod+Shift+T` toggles light/dark; `Mod+Ctrl+T` returns to automatic mode.
- `ember-theme light`, `ember-theme dark` and `ember-theme auto` select a mode.
  `ember-theme status` shows the configured mode and the current appearance.
- Noctalia updates the desktop color preference and Niri border. Thunar and
  Fcitx5 follow desktop appearance; OpenCode and Fastfetch follow Ghostty.

## Operational notes

- [Credentials and campus Wi-Fi](docs/runbooks/security-rotation.md) · [Desktop GPU and LocalLLM](docs/runbooks/desktop-gpu.md) · [OpenCode](modules/opencode/README.md) · [Pi](modules/pi/README.md) · [Design decisions](docs/adr/README.md)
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

Run `./scripts/check.sh` to evaluate both hosts and run the network, audio,
Syncthing, update, OpenCode plugin and Pi extension tests. To run a subset,
pass `update`, `opencode` or `pi`, as in `./scripts/check.sh pi`. These checks
do not build full systems, activate them or exercise live desktop sessions.
