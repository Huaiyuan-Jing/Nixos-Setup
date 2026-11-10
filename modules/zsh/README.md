# Zsh

Both hosts import `zsh.nix` through `modules/home/common.nix`. It replaces the
former Fish module and keeps the same shortcuts and helpers.

## Fish → Zsh mapping

| Fish | Zsh |
|---|---|
| `abbr -a js jj status` (and the other `jj` abbreviations) | `programs.zsh.zsh-abbr.abbreviations` |
| `bd`, `vpn`, `vpnd` abbreviations | same `zsh-abbr` set |
| `opencode2`, `opencode`, `oc` wrappers | functions in `zshrc.zsh` |
| `update` function | function in `zshrc.zsh` |
| fastfetch startup, GPG agent refresh | interactive block in `zshrc.zsh` |
| Fish default prompt | Starship (`programs.starship.enable`) |
| `cd` / no directory jumper | zoxide `z` and `zi` (`programs.zoxide.enable`) |
| direnv hook | `programs.direnv.enableZshIntegration` |

`zsh-abbr` expands an abbreviation in the command line on space/Enter, so the
expanded text stays editable, matching Fish rather than a plain alias.

### Inline suggestions

Autosuggestions try history first, then the Zsh completion engine if history
has no match (`autosuggestion.strategy = ["history" "completion"]`). This also
suggests commands, paths, options and arguments you have not used before,
whenever a completion exists — for example `ls --` ghosts `--all` and
`git ch` ghosts `checkout`. History wins when an entry matches, which is
usually what you want for repeated commands.

The gray suffix appears while typing; press Right at the end of the line to
accept it, or Tab for the normal completion menu. The ghost text only appears
for candidates that literally extend what you typed, so `cd /home/hyjing/Nix`
ghosts `os-Setup/`, while `cd /home/hyjing/nix` shows no ghost. Tab completion
is case-insensitive (`matcher-list 'm:{a-zA-Z}={A-Za-z}'`), so the latter still
completes to `Nixos-Setup/` on Tab. Upstream zsh-autosuggestions fetches
completion candidates with an empty matcher list and drops suggestions that do
not share the typed prefix, so case-insensitive ghost text is not possible
without patching the plugin.

Up/Down search history by substring (`historySubstringSearch`), so a fragment
such as `rebuild` finds `sudo nixos-rebuild switch` even when it is not at the
start of the line. Ctrl-R, Ctrl-T and Alt-C are fzf widgets.

Fish history is not imported automatically. A history-only strategy can look
broken just after migration because the new Zsh history has no matching entry.
See the [upstream strategy documentation](https://github.com/zsh-users/zsh-autosuggestions/tree/v0.7.1#suggestion-strategy).

### Spelling correction

Both hosts enable Zsh's built-in `CORRECT` and `CORRECT_ALL` in
`programs.zsh.setOptions`. After Enter, Zsh offers corrections for command
names and arguments (especially file paths), with confirmation before running.
At the prompt, `y` accepts, `n` keeps the original, `a` cancels and `e` returns
to editing. This is separate from inline autosuggestions.

During the trial, `unsetopt CORRECT_ALL` in a terminal keeps command-name
correction but disables argument correction for that shell. To make that
choice permanent on both hosts, remove `"CORRECT_ALL"` from `zsh.nix` and
rebuild; keep `"CORRECT"`.

### Plugin inventory

| Plugin | State | Notes |
|---|---|---|
| `zsh-autosuggestions` | installed | Home Manager option; history + completion strategies |
| `zsh-syntax-highlighting` | installed | Home Manager option |
| `zsh-completions` | installed | extra completion definitions via `plugins` |
| `fzf` | installed | `programs.fzf` with Zsh integration: Ctrl-R/Ctrl-T/Alt-C |
| `zoxide` | installed | `programs.zoxide`; `z`/`zi`, fzf-backed picker |
| `zsh-history-substring-search` | installed | Home Manager option; Up/Down substring search |
| `colored-man-pages` | not installed | oh-my-zsh-only plugin; colors need `LESS_TERMCAP_*` |
| `command-not-found` | not installed | NixOS option needs a `programs.sqlite` (nix-index database) |
| `sudo` (Esc Esc) | installed | Home Manager loads only `plugins/sudo` from locked `pkgs.oh-my-zsh`; the framework stays disabled |
| `extract` (`x`) | installed | Home Manager loads only `plugins/extract` from locked `pkgs.oh-my-zsh`; the framework stays disabled |

The [sudo plugin](https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/sudo)
adds/removes `sudo` on the current command with Esc Esc. On an empty line it
recalls the previous command and prefixes it; editor commands such as
`nvim /etc/hosts` become `sudo -e /etc/hosts`. It only edits the command line:
Enter is still required to execute, and sudo authentication is unchanged.

### Archive extraction

`extract` (alias `x`) comes from the pinned Oh My Zsh `extract` plugin. It
creates a directory named after the archive, extracts into it, and lifts the
contents up when the archive has a single top-level entry.

```zsh
x archive.zip
x -r archive.tar.zst         # remove the archive after success
x -t ~/Downloads archive.7z  # extract into an existing directory
```

Backends are installed by `modules/home/common.nix`: `7za`, `unrar`, `unzip`,
`cabextract`, `rpm2cpio`, `lzip`, `lz4`, `lrzip`, `zpaq`, `zlib-flate` (qpdf),
`ar` (binutils), plus `tar`, gzip/bzip2/xz/zstd, cpio and the parallel
`pigz`/`pbzip2`/`pixz` variants. This covers the plugin's tar.*, zip-family,
rar, 7z, rpm, deb, cab/exe, cpio, gz/bz2/xz/zst/lz4/lzma/Z/zpaq/zlib branches.
Keep the package list and `checks/29-zsh.nix` in sync when changing it.

## Home Manager and NixOS split

- Home Manager owns `~/.zshrc` (`programs.zsh.initContent`), completion,
  autosuggestions, syntax highlighting, the `zsh-completions`, `sudo` and
  `extract` plugins, `zsh-abbr`, substring history search, history, Starship,
  zoxide, the fzf key bindings and the direnv hook. Starship owns
  `PROMPT`/`RPROMPT`;
  `zshrc.zsh` deliberately sets neither. Zoxide adds `z`/`zi` without replacing
  `cd`; fzf provides the `zi` picker plus Ctrl-R/Ctrl-T/Alt-C.
- `zshrc.zsh` is guarded by `[[ -o interactive ]]`, so checks can source it in a
  non-interactive shell to inspect functions without starting fastfetch or the
  GPG agent.
- NixOS enables Zsh, adds it to `/etc/shells`, disables the default SUSE prompt
  and leaves `compinit` to Home Manager (`enableGlobalCompInit = false`).
- `ABBR_USER_ABBREVIATIONS_FILE` is pinned in `programs.zsh.localVariables` so
  a stale `~/.config/zsh/abbreviations` cannot shadow the declarative set.

## Updating dependencies

`update` fetches/rebases with Jujutsu, updates `flake.lock`, starts
`nix flake check --no-build` in the background (all hosts and every check),
rebuilds and switches this host while that check runs, then commits the
lockfile, moves `master` and pushes **only if both the check and the rebuild
succeeded**. Every failed step stops the sequence with a nonzero status;
failed updates or checks leave the lockfile available for inspection without
committing or pushing it. Because the check runs concurrently, a failing check
leaves the host already switched to the new lock; roll back with
`sudo nixos-rebuild switch --rollback` if you want the previous generation
back before fixing the check. The caller's directory and directory stack are
preserved, including on failure.

Jujutsu can return success from a rebase that introduces conflicts. `update`
checks the working copy **and all its ancestors** before fetching and after
rebasing, and stops before invoking Nix if any are conflicted. Inspect with:

```sh
jj status
jj log -r '::@ & conflicts()'
```

Resolve the conflicts before retrying. If the conflicted commit is the parent,
edit the files in the working copy, review `jj diff`, then squash only the
resolution paths into that parent (for example,
`jj squash --use-destination-message -- flake.lock`). Resolving the working-copy
file alone does not resolve the ancestor. Compare both dependency pins before
choosing a lockfile resolution; do not blindly drop other inputs' updates.

To use a repaired helper before a system rebuild installs the new `~/.zshrc`:

```zsh
source ~/Nixos-Setup/modules/zsh/zshrc.zsh
```

## Verify and apply

```sh
nix flake check --no-build
nix build '.#checks.x86_64-linux.29-zsh' --no-link -L
nix build '.#checks.x86_64-linux.25-opencode2' --no-link -L
# Apply on each target host:
sudo nixos-rebuild switch --flake ".#$(hostname)"
```

Quote the entire flake argument, including `.#`. With `EXTENDED_GLOB` enabled,
an unquoted `#` is a pattern operator; quoting only `"$(hostname)"` still causes
`zsh: no matches found` before Nix runs.

Check 29 pins the shell, plugins, abbreviations, functions, case-insensitive
completion, substring history search and fzf integration; check 25 probes the
OpenCode wrappers. Check 29 also exercises the configured suggestion
strategies for both hosts: unseen commands/paths with empty history, and
history taking priority when an entry matches.
It also runs the deployment example with stubbed commands under `EXTENDED_GLOB`
to catch quoting regressions without invoking sudo or rebuilding.
The standalone sudo plugin is tested in a real ZLE session for Esc Esc
prefix/removal, history recall and `sudo -e`, without executing the edited line.
Check 29 also tests `update`'s failure boundaries and success paths with stubbed
external commands, plus ancestor-conflict detection after a real, isolated
Jujutsu rebase. These probes never fetch, push or rebuild the system.

## Caveats

`~/.config/zsh-abbr/user-abbreviations` is generated by Home Manager, so
`abbr --add` at runtime is not persistent — edit
`programs.zsh.zsh-abbr.abbreviations` and rebuild. The `zsh-abbr` package is
unfree (CC BY-NC-SA); the repository already enables
`nixpkgs.config.allowUnfree`. Existing `~/.config/fish` runtime state is no
longer managed, and the login shell changes only after a new session.
