# Yazi (both hosts)

`yazi.nix` is imported by `modules/home/common.nix`. Home Manager installs the
locked nixpkgs Yazi, the official Piper previewer and the Starship header plugin,
generates the TOML/Lua configuration, and adds preview tools to Yazi's own PATH.
No `ya pkg add` or new flake input is needed. Keep these files declarative rather
than editing `~/.config/yazi`.

## Start and navigate

```zsh
y                                                   # local browser
y sftp://truenas//mnt/Data/jellyfin_media_lib          # TrueNAS media library
```

- `g s`: go to the TrueNAS media library in the current tab.
- `t s`: open the same directory in a new tab.
- `g Space`: enter a local path or configured VFS URL interactively.
- `q`: quit and let `y()` follow a valid local directory; `Q`: quit without following.
- `w`: background task manager; `~` / `F1`: keybinding help.

`modules/zsh/zshrc.zsh` contains the exact current upstream `y()` wrapper.
Home Manager's older wrapper is disabled to avoid defining it twice. A remote
VFS URL is not a local directory, so quitting there leaves the shell CWD alone.

## Smart plugins and system clipboard

Three additional plugins are pinned from `pkgs.yaziPlugins`; no `ya pkg add`
state is involved.

- `F` runs `smart-filter`: realtime filtering, automatic entry when the filter
  leaves a single directory, and open-on-submit. The native `f` filter remains
  on `f` (smart-case, no open-on-submit), so the plugin can be tried without
  losing the old behaviour.
- `p` runs `smart-paste`: paste into the hovered directory, or into the CWD when
  a file is hovered. `P` keeps Yazi's native paste-overwrite action.
- `y` and `x` yank/cut as before and mirror the file list to the system
  clipboard. `<C-p>` pastes files from the system clipboard into the current
  directory, with overwrite/rename/skip prompts on name conflicts.

The plugin is installed as `system-clipboard`, not `clipboard`: Yazi 26.9.1
ships a built-in plugin under the name `clipboard`, and invoking a custom
plugin with that name prints a deprecation popup. The pinned package is still
`pkgs.yaziPlugins.clipboard` (XYenon's plugin).

The system-clipboard plugin uses `wl-copy`/`wl-paste` from `wl-clipboard`,
already in `extraPackages`. It handles regular local files only: TrueNAS SFTP
entries are skipped, and a TTY/SSH session without a display server makes
copy/paste a silent no-op. `x` writes the same `text/uri-list` as copy, so GUI
applications receive copied files rather than a true cut.

## Starship header

`starship.yazi` replaces Yazi's default header with the same Starship prompt used
by Zsh. It runs `starship prompt` on each directory/tab change, and `starship` is
in Yazi's `extraPackages` so the header also works when Yazi is launched outside a
login shell. Home Manager links the plugin from nixpkgs; `setup = true` emits
`require("starship"):setup()` into the generated `~/.config/yazi/init.lua`.

The prompt reads the normal `~/.config/starship.toml` (or Starship's defaults).
Configure it through `programs.starship` rather than editing `~/.config/yazi`.
A Starship theme with a background colour needs the plugin's documented
`Tab.build` override, which conflicts with `full-border` (not enabled here).

## TrueNAS authentication and security

The VFS domain `truenas` connects as `truenas_admin` to
`truenas-scale.tailf23c91.ts.net:22`. Its absolute media path has **two slashes**
after the domain: `sftp://truenas//mnt/Data/jellyfin_media_lib`. This is Yazi's VFS
alias syntax, not the original conventional `sftp://user@hostname/path` URL.

Authentication uses each host's runtime `$SSH_AUTH_SOCK`. On each host:

```zsh
ssh-add -l
# If an agent is running but the appropriate key is missing:
ssh-add ~/.ssh/id_ed25519       # substitute your actual key path
```

If no agent is available in that terminal, start one for the shell session with
`eval "$(ssh-agent -s)"` before `ssh-add`. The matching public key must already be
authorized for `truenas_admin` on TrueNAS. This module does not generate keys,
change SSH identities, enable a second agent or store authentication credentials.
Never add `password`, `key_passphrase` or private-key contents to Nix configuration:
generated configuration is readable in the Nix store.

**Accepted limitation:** Yazi 26.9.1's native SFTP handler unconditionally accepts
the server public key; it does not consult OpenSSH `known_hosts`. The user chose
native SFTP after this limitation and the SSHFS/OpenSSH alternative were explained.
Tailscale supplies an authenticated network layer but does not implement SSH
host-key pinning for Yazi. Do not present `ssh`/`sftp` host-key verification as a
fix for the native client. Recheck upstream when updating Yazi.

Native SFTP also does not automatically inherit all of `~/.ssh/config` (including
complex jump-host setups). This connection uses an explicit host/user/port and no
agent forwarding. The module opens no firewall ports or background mounts.

Remote previews/opening may require downloading files into local cache first;
large media can consume substantial bandwidth and disk. Uncached files may show
Yazi's VFS/download placeholder: use its download action rather than expecting
every remote video to preview immediately. Cache contents are runtime state, not
Syncthing-managed configuration. Clear preview cache with `yazi --clear-cache`
when necessary; review separately any downloaded remote files.

## Preview coverage

Native Yazi previewers remain intact; only extra rules and the fallback are added.
The package keeps its built-in helper tools and uses `7zz-rar` for RAR support.

| File type | Preview |
| --- | --- |
| Text/source, JSON/NDJSON | Native syntax highlighting / JSON formatting |
| Raster images, SVG, AVIF/HEIC/JXL, fonts | Native image/font preview; ImageMagick/resvg backends |
| Video, PDF | Native video thumbnails and PDF pages |
| Archives, packages and supported disk images | Native 7-Zip listing/extraction |
| Markdown | Glow terminal rendering |
| DOCX, ODT, RTF, EPUB, FB2 | Pandoc plain-text content |
| HTML/XHTML, RST, Org, LaTeX | Pandoc plain-text rendering |
| Jupyter notebooks | Stored text/code/output through Pandoc, **without executing cells** |
| Legacy DOC, XLS, PPT | Catdoc text / CSV / slide-text extraction |
| XLSX | CSV text of the default first worksheet via xlsx2csv |
| CSV, TSV | Miller table view, first 100 records |
| SQLite | Read-only schema, not arbitrary table contents |
| Parquet | Schema and file metadata, not a full dataset scan |
| Audio | MediaInfo codec/tag metadata (no cover-art plugin) |
| DjVu | Embedded/OCR text via DjVuLibre; scanned pages without text remain empty |
| PPTX, ODS/ODP, MOBI/AZW/AZW3 | ExifTool metadata, **not full document content** |
| Other/binary files | File identification and first 4 KiB as a hex dump |

Piper passes local file paths to command-backed readers, including downloaded
remote files. Arguments are quoted; Pandoc uses `--sandbox` and no filters or PDF
engine. Extended readers have a 20-second timeout. DRM/encrypted documents,
unsupported codecs, malformed files and very large files can still fail to
preview. Office text extraction intentionally avoids starting LibreOffice and
its GUI profile merely to hover over a file. Plugins are pinned by nixpkgs, not
updated independently with `ya pkg upgrade`.

## Verification and deployment

```zsh
nix flake check --no-build
nix build '.#checks.x86_64-linux.33-yazi' --no-link
# Run on EACH target host to install/activate its configuration:
sudo nixos-rebuild switch --flake ".#$(hostname)"
exec zsh
```

Check 33 verifies both hosts' package/configuration contracts, Zsh directory
following and cleanup (including spaces/newlines, invalid paths and remote URLs),
generated TOML/Lua, the pinned smart-filter/smart-paste/system-clipboard plugins and
their keymaps, `wl-clipboard` availability, actual document/data/media reader
fixtures, SVG/archive/video/PDF backends, and real Yazi/Piper/Glow plus
Starship-header rendering in an isolated pseudo-terminal.
It uses no network or personal SSH credentials. Live TrueNAS access is a separate
read-only manual probe; success on desktop does not prove framework's agent/key
has been set up.

Sources: [quick start](https://yazi-rs.github.io/docs/quick-start/#shell-wrapper),
[installation](https://yazi-rs.github.io/docs/installation/#nix),
[VFS](https://yazi-rs.github.io/docs/configuration/vfs/),
[Piper](https://github.com/yazi-rs/plugins/tree/main/piper.yazi),
[smart-filter](https://github.com/yazi-rs/plugins/tree/main/smart-filter.yazi),
[smart-paste](https://github.com/yazi-rs/plugins/tree/main/smart-paste.yazi),
[clipboard plugin](https://github.com/XYenon/clipboard.yazi),
[Pandoc sandbox](https://pandoc.org/MANUAL.html#option--sandbox), and
[26.9.1 SFTP handler](https://github.com/sxyazi/yazi/blob/v26.9.1/yazi-vfs/src/engine/sftp/conn.rs).
