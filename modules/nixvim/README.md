# Shared Nixvim

All hosts import `nixvim.nix` through the common Home Manager configuration.
Nixvim is the default editor (`EDITOR` and `VISUAL`). Launch with `nvim`;
`vi` and `vim` are not aliases.

## Desktop text-file defaults

File-manager/XDG opens of editable text use `nvim.desktop` on both hosts, rather
than Calibre. `mime-types.nix` is the shared allowlist for the desktop entry and
the existing managed `mimeapps.list`: plain text, Markdown (including aliases),
source/scripts, build/config files, JSON/JSON5, YAML, TOML, XML, CSV, logs and
patches. Add supported formats there, with representative coverage in check 37.

The Home Manager entry launches the configured Ghostty with
`<ghostty> -e <configured-nvim> -- %F`, with absolute executable paths and
`Terminal=false`. Multiple filenames stay separate literal arguments, including
spaces, Unicode, shell metacharacters and leading-dash basenames; no shell
command string or external terminal-discovery helper is involved.

HTML/XHTML, HTTP/HTTPS and PDF retain LibreWolf defaults. SVG and other images,
ebooks, Office/rich-text documents, archives and audio/video are not editor
associations; installed dedicated handlers remain available, and File Roller
keeps its archive defaults. This is an explicit allowlist, not every descendant
of `text/plain` or XML: those include rich documents and media playlists.

Four protected subtypes previously had only inherited text/XML handlers.
`modules/home/common.nix` preserves their measured old effective defaults:
`text/richtext`, `text/enriched` and `application/vnd.apple.mpegurl` stay with
`calibre-ebook-viewer.desktop`; `application/xspf+xml` stays with `librewolf.desktop`.
Each has both a Default Applications entry and an Added Associations entry,
because the existing desktop entries did not advertise those exact types.
This prevents the new Neovim parent defaults from capturing them; it preserves
legacy behavior rather than choosing a new rich-document/media application.

A desktop launch inherits the graphical session's environment, not a project's
devShell. Start from the project shell as described below when language tools
are needed.

## Provenance and maintenance

The starting point is [wverac/nixvim](https://github.com/wverac/nixvim), inspected
at commit `6f5f98ff07b19ab09657a530f992b3ccc989b5af`. This is a local adaptation
of its Catppuccin, nvim-cmp, Telescope, Neo-tree, bufferline, lualine, which-key,
Gitsigns, Trouble and Markdown experience, rather than a dependency on its
standalone package. Upstream changes are considered individually.

`flake.lock` pins official Nixvim and its own compatible nixpkgs. Keep that
nixpkgs independent of the system input: its Neovim, plugins and parser queries
are tested together. Both hosts produce the same configured editor package.
`wrapRc` embeds the configuration so the exact editor can be built and tested
without activating Home Manager.

## Project boundary

The global editor supplies plugins, selected Nix-built Treesitter parsers and
generic search/clipboard utilities. Language servers and formatters are **bare
commands from the inherited project PATH**, not packages in the editor wrapper.
No tool or parser is automatically downloaded at runtime.

Supply `nixd` and `alejandra` in the project environment. Shared runtimes with
independent consumers, such as Node.js for Archify, remain installed.

The editor keeps lightweight language mappings in `languages.nix`:

| Files | LSP executable | Formatter executable |
|---|---|---|
| Nix | `nixd` | `alejandra`, otherwise `nixfmt` |
| Rust | `rust-analyzer` | `rustfmt` |
| C/C++ | `clangd` | `clang-format` |
| JavaScript/TypeScript, JSX/TSX | `typescript-language-server` | `prettier` |
| Typst | `tinymist` | `typstyle` |
| Shell | `bash-language-server` | `shfmt` |
| Lua | `lua-language-server` | `stylua` |
| Markdown | `marksman` | `prettier` |
| JSON/YAML | — | `prettier` |
| TOML | — | `taplo` |

Supply any additional resources a server needs in the devShell too: for example
TypeScript for `typescript-language-server`, Cargo/rustc for Rust, and project
compile commands for clangd. Verilog is not configured. Flex (`.l`, `.lex`,
`.flex`) uses the builtin Lex filetype/highlighting, without a custom parser.

### Entering a project

Zsh loads direnv through Home Manager (`programs.direnv.enableZshIntegration`);
nix-direnv handles `use flake`. A project's `flake.nix` alone
does not activate its environment: add an `.envrc` containing:

```sh
use flake
```

Run `direnv allow` in that project, then start `nvim` from the resulting shell.
Alternatively use `nix develop -c nvim`. **One editor session uses one project
environment.** Reopen the editor from the other project's shell when changing
projects; `:cd` does not refresh PATH or restart language servers.

For example, a Nix project's own flake could expose:

```nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs = {nixpkgs, ...}: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};
  in {
    devShells.${system}.default = pkgs.mkShell {
      packages = [pkgs.nixd pkgs.alejandra];
    };
  };
}
```

Tool versions are pinned by that project's lock file. Missing tools simply
disable the corresponding capability; there are no repeated startup errors.
`:ProjectTools` reports LSP commands and configured formatter availability;
`:ConformInfo` provides detailed formatter diagnostics for the current buffer.

## Editing behavior

- Catppuccin Mocha, opaque editor backgrounds. All hosts install JetBrainsMono
  Nerd Font and Ghostty selects it. Ghostty's terminal opacity is separate.
- Eight-space, space-based fallback indentation, including after builtin
  filetype plugins. Neovim's builtin EditorConfig and project formatter settings
  take precedence. Formatting can therefore produce a different indentation.
- Autosave is plugin-driven (`auto-save.nvim`). A modified file buffer is written
  when leaving insert mode (after a short debounce), when leaving the buffer,
  and when the window loses focus. Nothing is written mid-insert, and unnamed or
  special buffers (help, Neo-tree, terminals) are skipped. `:ASToggle` pauses it
  for the session. Persistent undo is enabled.
- Brackets and single/double quotes auto-pair with nvim-autopairs. Typing the
  closing delimiter skips the existing one; Backspace removes an empty pair.
- Conform is the sole formatting entry point. Saves — manual or automatic —
  format when a configured formatter is available; manual formatting explains
  when none is available. LSP formatting fallback is disabled; `gq` also routes
  through Conform.
- Selected language/config parsers are installed through Nix, without runtime
  compilation. No dashboard, terminal plugin, browser preview, Git command UI,
  debugger or AI integration is included. Gitsigns only displays changes.
  Neo-tree exposes filesystem/buffer views, with its Git action source disabled.
  Manual LSP actions explain when no attached server supports the action.

### Main bindings

Leader is Space.

| Binding | Action |
|---|---|
| `<leader>e` | File tree |
| `<leader>tf`, `tg`, `tr`, `tb` | Files, text search, recent files, buffers |
| Tab / Shift-Tab | Next / previous buffer |
| Ctrl-h/j/k/l | Window navigation |
| `<leader>b`, `<leader>X` | New / close buffer |
| `<leader>xf` | Manual formatting (`:Format`) |
| `<leader>lt` | Project tools (`:ProjectTools`) |
| `<leader>ld` | Diagnostics list |
| `[d`, `]d` | Previous / next diagnostic |
| `gd`, `gr`, `K` | LSP definition, references, hover, when attached |
| `<leader>lr`, `<leader>la` | LSP rename / code action, when attached |

## Verification and deployment

```sh
nix flake check --no-build
nix build '.#checks.x86_64-linux.37-text-file-handler' '.#checks.x86_64-linux.26-default-browser' '.#checks.x86_64-linux.34-archive-handler' --no-link -L
nix build '.#checks.x86_64-linux.23-nixvim-runtime' --no-link -L
nix build '.#nixosConfigurations.framework.config.home-manager.users.hyjing.programs.nixvim.build.package' --no-link
```

Check 22 evaluates every host's editor/default/toolchain boundary. Check 23
ensures all hosts share the package and runs headless integration tests both
without language tools and with real project-provided nixd/Alejandra. It covers
filetypes/parsers, missing-tool behavior, EditorConfig precedence, LSP attachment
and save/manual/`gq` formatting. It also tests actual insert-mode bracket/quote
pairing, closing-delimiter skipping and paired deletion, autosave on insert
leave, buffer leave and focus loss (with unnamed buffers left untouched), and
checks the file tree's resolved sources and missing-LSP action messages. Test
tools are dependencies of the check only.

Check 37 verifies both hosts' text defaults and configured launcher, validates
the generated desktop file, and runs real GIO resolution against competing
Calibre, LibreWolf and LibreOffice entries plus headless protected-format viewers.
It compares protected-type defaults from a frozen old browser/archive policy
(with only the old PDF added association) against the final associations plus
the generated Neovim entry, including SVG, FictionBook, RTF, flat-XML Office
formats and playlists. The old fixture contains none of the new preservation
entries; the four legacy fallback handlers are independently asserted before
and after. A terminal capture double replaces only Ghostty for a bounded,
headless multi-file `gio launch` argument test; it does not start a graphical
terminal or edit files. Checks 26 and 34 retain browser/archive regression
coverage.

Deploy on each target host with `sudo nixos-rebuild switch --flake '.#<host>'`.
That activation installs the desktop entry and text associations; repository
edits alone do not change running defaults, and no `xdg-mime default` commands
are needed.
After switching, reopen the login session for editor environment variables and
restart Ghostty for its font setting.

Helix and its custom Flex parser have been removed. Check 15 verifies that
neither host installs the editor or deploys its configuration/runtime files.
After switching each host, remove any remaining Helix-only runtime state:

```sh
rm -rf -- "${XDG_CONFIG_HOME:-$HOME/.config}/helix" \
  "${XDG_CACHE_HOME:-$HOME/.cache}/helix" \
  "${XDG_DATA_HOME:-$HOME/.local/share}/helix" \
  "${XDG_STATE_HOME:-$HOME/.local/state}/helix"
command -v hx # should find nothing outside an explicitly entered devShell
```

Old NixOS/Home Manager generations can retain the package in the Nix store for
rollback; normal generation cleanup and garbage collection reclaim it later.
