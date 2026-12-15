# Zsh

Both hosts import `zsh.nix` through `modules/home/common.nix`. It replaces the
former Fish module and keeps the same shortcuts and helpers.

## Fish → Zsh mapping

| Fish | Zsh |
|---|---|
| `abbr -a js jj status` (and the other `jj` abbreviations) | `programs.zsh.zsh-abbr.abbreviations` |
| `bd`, `vpn`, `vpnd` abbreviations | same `zsh-abbr` set |
| `opencode`, `oc` wrappers | functions in `zshrc.zsh` |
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
Changing one list without the other leaves a format the `extract` plugin
cannot unpack.

## Home Manager and NixOS split

- Home Manager owns `~/.zshrc` (`programs.zsh.initContent`), completion,
  autosuggestions, syntax highlighting, the `zsh-completions`, `sudo` and
  `extract` plugins, `zsh-abbr`, substring history search, history, Starship,
  zoxide, the fzf key bindings and the direnv hook. Starship owns
  `PROMPT`/`RPROMPT`;
  `zshrc.zsh` deliberately sets neither. Zoxide adds `z`/`zi` without replacing
  `cd`; fzf provides the `zi` picker plus Ctrl-R/Ctrl-T/Alt-C.
- `zshrc.zsh` is guarded by `[[ -o interactive ]]`, so sourcing it in a
  non-interactive shell exposes the functions without starting fastfetch or the
  GPG agent.
- NixOS enables Zsh, adds it to `/etc/shells`, disables the default SUSE prompt
  and leaves `compinit` to Home Manager (`enableGlobalCompInit = false`).
- `ABBR_USER_ABBREVIATIONS_FILE` is pinned in `programs.zsh.localVariables` so
  a stale `~/.config/zsh/abbreviations` cannot shadow the declarative set.

## Updating dependencies

`update` fetches/rebases with Jujutsu, updates `flake.lock`, rebuilds and
switches this host, then commits the lockfile, moves `master` and pushes **only
if the rebuild succeeded**. Every failed step stops the sequence with a nonzero
status; a failed switch leaves the lockfile available for inspection without
committing or pushing it. After fetch, rebase and lock update, the command
compares the target system path with `/run/current-system`. It also records a
pending switch in `${XDG_STATE_HOME:-$HOME/.local/state}/nixos-setup`, because a
failed activation can move the link before exiting. Only a successful switch
clears the marker. If the target is already active, the lockfile is unchanged,
and no switch is pending, it skips the switch. Only the current host is evaluated, so after a
nixpkgs bump run `nix flake check --no-build` (or switch the other host) to
confirm it still evaluates; a switch that already happened can be reverted with
`sudo nixos-rebuild switch --rollback`. The caller's directory and directory
stack are preserved, including on failure.

### Timeline and reports

`update` times each stage. Before a switch it runs `nix build --dry-run`
on the evaluated system derivation (15-second limit). Estimates depend on
cache availability; missing data is marked unknown. The switch uses the
native Nix progress display in the existing PTY so retries see the original
diagnostics. After activation, the report compares the actual old and new
systems, including Home Manager dependencies, and records publication status
even if the push fails. A change from the booted kernel image recommends a
reboot. Report failures do not trigger another switch or change its exit code.

```sh
update --last                  # Summary of the last successful switch
update --last --full           # All version changes, additions and removals
update --history               # Up to 30 saved reports for this host
update --history 34 --full     # Most recent saved switch to generation 34
update --diff 33 34            # Compare two existing generations
update --diff 33 --full        # Compare generation 33 against the active system
update --help
```

Queries run before authentication and perform no network or update operations.
`--full` is optional for each individual report. Store names are not a list
of explicitly installed apps. Common companion outputs such as `-doc` and
`-dev` are folded into the base package if present in either system. The comparison removes
common versions before classifying changes; an added version may coexist with
an older one. Ambiguous version sets are shown together, not paired up.
The bars rank new paths with the same name and version but a different hash.
Sizes are uncompressed NAR sizes, **not** transfer sizes or disk space freed.

The Python helper (`update_report.py`, pinned alongside Python by Home Manager)
saves structured reports under `${XDG_STATE_HOME:-$HOME/.local/state}/nixos-setup/updates/<host>/`.
It keeps the last 30 activation events, including repeated generations, with
no command logs or credentials. `--history` and `--last` survive GC and start
with the first switch performed by this version of `update`. `--diff` needs
the generations still on disk but works for switches predating the helper.
Use `NO_COLOR=1` to disable report colors.

### Authorization and retries

Every interaction happens in the first seconds, before the first network step,
so the run can be left unattended afterwards (ADR 0021). Right after the
conflict check `update` runs `sudo -v` (the YubiKey touch or the password),
reads `nix/github-token` from pass (any pinentry appears now) and checks
`gh auth token --hostname github.com` locally (a logged-out gh or a locked
keyring shows up now, as a warning). A background `_update_sudo_keepalive`
refreshes the timestamp with `sudo -n -v` every 60 seconds; update's EXIT trap
stops it on return, and because zsh skips that trap when Ctrl-C kills the
subshell, the loop also exits as soon as its parent process is gone. Fetch is
anonymous HTTPS (the repository is public). The push authenticates through
gh's credential helper with `GIT_TERMINAL_PROMPT=0` and an empty
`GIT_ASKPASS` (git consults `SSH_ASKPASS`, a desktop dialog, before the
terminal setting; the empty value ends that chain): bad credentials fail at
once instead of waiting for a username, and the commit stays local for a later
`jj git push`.

`nix flake update` resolves branch-tracking `github:` inputs through
`api.github.com`. `update` passes the per-host token from
`pass show nix/github-token` through `NIX_CONFIG` for that command only, raising
the quota from the public IP's shared 60/hour to 5,000/hour. Without the pass
entry it warns and uses the unauthenticated quota. The token is never written to
disk; see `docs/runbooks/security-rotation.md` for creation, copying and
rotation.

Every network step retries up to four times, five seconds apart, when the
failure looks transient (DNS resolution, unreachable network, connection or
operation timeout, reset, a 502/503/504 from the forge, a failed TLS handshake
or a broken HTTP/2 stream — in both ssh and curl wording): `jj git fetch`,
`jj git push` and the `nixos-rebuild switch` itself. This host's Wi-Fi drops its link periodically, and `update` should not
abort over a few seconds of downtime. Any other failure -- authentication
(including HTTP 403), missing repository, conflicts -- stops immediately.

Each attempt runs under `script` (util-linux, already in the system path) so
the child keeps a pseudo-terminal. Piping output — `tee` or command
substitution — makes nix, jj and git drop their coloured, live progress output,
so the log is captured by `script` instead of a pipe, and the transient check
reads that log only after a failure. The rebuild runs as
`sudo -- script -qec 'nixos-rebuild …' <log>` rather than `script` around
`sudo`: sudo's timestamp is per terminal, so only a sudo started on update's own
terminal reuses the opening `sudo -v`, not one inside the new pty `script`
creates. Its log lives in a private `mktemp -d` directory, because
`fs.protected_regular` stops root from opening a user-owned file directly in
sticky `/tmp`. The rebuild adds `--fallback` on the last
attempt only. Without `--fallback` a substituter miss aborts the whole switch
(`no substituter that can build it`); with it on every attempt an unreachable
cache would compile the entire system from source instead of failing fast and
retrying.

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
zsh -f tests/zsh/update.zsh          # Simulates retry and publication without switching or pushing.
zsh -f tests/zsh/update-helpers.zsh  # Keepalive, transient-error and rebuild helpers, sudo stubbed.
python3 tests/zsh/update-report.py   # Package sets, history, preview and report rendering.
nix flake check --no-build
# Apply on each target host:
sudo nixos-rebuild switch --flake ".#$(hostname)"
```

Quote the entire flake argument, including `.#`. With `EXTENDED_GLOB` enabled,
an unquoted `#` is a pattern operator; quoting only `"$(hostname)"` still causes
`zsh: no matches found` before Nix runs.

Verify by hand after switching on each host: completion is case-insensitive for
paths and options, an unseen command shows a grey ghost suggestion that history
takes priority over once it matches, Ctrl-R/T/Alt-C are fzf, `z <dir>` jumps,
and the abbreviations in `zsh-abbr` expand. Esc Esc inserts `sudo ` and Esc Esc
on a recalled history line removes it, and `x <archive>` extracts. `/bin/zsh -f`
sourcing `modules/zsh/zshrc.zsh` is a safe way to inspect the functions without
starting fastfetch or the GPG agent.

## Caveats

`~/.config/zsh-abbr/user-abbreviations` is generated by Home Manager, so
`abbr --add` at runtime is not persistent — edit
`programs.zsh.zsh-abbr.abbreviations` and rebuild. The `zsh-abbr` package is
unfree (CC BY-NC-SA); the repository already enables
`nixpkgs.config.allowUnfree`. Existing `~/.config/fish` runtime state is no
longer managed, and the login shell changes only after a new session.
