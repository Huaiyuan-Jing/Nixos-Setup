---
status: accepted
---

# Zsh replaces Fish, managed by Home Manager

**Context**: The shell was configured as Fish through a source-managed `modules/fish/fish.nix` and `config.fish`. That file held the interactive startup (fastfetch, GPG agent), Jujutsu/bypy/VPN abbreviations, the `opencode`/`oc` wrappers and the `update` function. The user asked to replace Fish with Zsh, keep the Fish-like interaction model and preserve every shortcut, while letting Home Manager manage plugins.

**Decision**: Replace the Fish module with `modules/zsh/zsh.nix` plus `modules/zsh/zshrc.zsh`.

- The system login shell becomes `pkgs.zsh`; NixOS enables Zsh completion, disables the default SUSE prompt and does not run a second global `compinit`.
- Home Manager owns completion, autosuggestions, syntax highlighting, the `zsh-completions` plugin and `zsh-abbr`. `zsh-abbr` reproduces Fish's auto-expanding abbreviations; the former `js`, `jl`, `jd`, `jn`, `jsq`, `jg`, `jgp`, `jgf`, `jund`, `bd`, `vpn` and `vpnd` commands are declared in Nix.
- `zshrc.zsh` preserves the Fish-style prefix history search, word/line keybindings, fastfetch/GPG startup, `opencode`/`oc` wrappers and the `update` function. Direnv and nix-direnv hook into Zsh through `programs.direnv.enableZshIntegration`. Starship owns the prompt and zoxide provides `z`/`zi`; both are Home Manager-managed.
- `checks/29-zsh.nix` pins the shell, plugin stack, abbreviations and functions. Check 25 now probes the Zsh OpenCode wrappers, and check 05 checks the Zsh config for the removed ollama references.

Considered options: keep Fish alongside Zsh (the request was a full replacement); use oh-my-zsh or Prezto (heavier than the five features needed); use ordinary Zsh aliases instead of `zsh-abbr` (aliases do not expand visibly in the command line, so they do not reproduce Fish abbreviations).

**Consequences**: `~/.config/zsh-abbr/user-abbreviations` is a Home Manager-managed file, so runtime `abbr --add` changes are not persistent — edit `modules/zsh/zsh.nix` and rebuild instead. The `zsh-abbr` package is unfree (CC BY-NC-SA); the repository already enables `nixpkgs.config.allowUnfree`. Existing `~/.config/fish` runtime state is left on disk but is no longer managed by this repository, and the login shell changes only after a new session.
