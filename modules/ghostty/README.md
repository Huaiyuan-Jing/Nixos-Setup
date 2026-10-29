# Ghostty

Both hosts share `ghostty.nix` through `modules/home/common.nix`. Home Manager
installs Ghostty from locked nixpkgs and generates `~/.config/ghostty/config`.
Zsh is configured by Home Manager ([`modules/zsh/zsh.nix`](../zsh/zsh.nix));
Ghostty's native shell integration handles Zsh without a separate
terminal-side shell config.

The font remains JetBrainsMono Nerd Font, the theme is Everforest Dark Hard,
and background opacity is 0.95. `background-opacity-cells = true` applies that
opacity to explicit cell backgrounds too, including OpenCode's panels. Text
remains opaque; other TUIs' painted backgrounds also inherit this opacity.
Niri's `Mod+Return` launches Ghostty, with the existing 80%-width window rule
matching its default Wayland app-id, `com.mitchellh.ghostty`.

New windows start in the user's home directory (`working-directory = home`,
`window-inherit-working-directory = false`). Ghostty otherwise inherits the
previously focused window's directory, which can make `Mod+Return` reopen a
project folder. Tabs and splits retain their default directory inheritance.

Selecting text automatically copies it to both the system and selection
clipboards (`copy-on-select = clipboard`). Paste with `Ctrl+Shift+V` in Ghostty
or `Ctrl+V` in other applications.

Background blur is deliberately omitted: [Ghostty's blur support](https://ghostty.org/docs/config/reference#background-blur)
depends on the compositor (macOS and selected Linux desktops such as KDE), and
does not provide the old blur intensity under this Niri setup. There is no
separate dynamic-opacity enable switch to migrate; change `background-opacity`
in the module and apply the configuration. Editor color settings remain unchanged,
but their painted backgrounds also inherit Ghostty's opacity.
The OpenCode Zsh wrappers still set `TERM=xterm-256color` for TUI compatibility;
Ghostty itself keeps its native TERM.

## Verify and apply

```sh
nix flake check --no-build
nix build '.#checks.x86_64-linux.28-ghostty' '.#checks.x86_64-linux.25-opencode2' --no-link -L
# Apply on each target host:
sudo nixos-rebuild switch --flake ".#$(hostname)"
```

Check 28 evaluates both hosts' package/configuration migration and Niri bindings,
then validates both generated files with the actual Ghostty CLI in an isolated
home and checks the parsed home-directory policy. Check 25 probes all OpenCode
entry points with inherited `xterm-ghostty`.

Niri reads the repository through an out-of-store symlink, so the shortcut
changes immediately, **before Ghostty is installed by the switch**. Keep an
existing terminal open until the switch succeeds. The switch removes the old
managed terminal package/config link; unmanaged files and old generations are
not deleted.

After switching, open a new terminal with `Mod+Return` and verify its font,
transparency and width on each host. If desktop activation fails after the first
install, log out and back in to refresh D-Bus/systemd discovery. See the
[upstream integration notes](https://ghostty.org/docs/linux/systemd).

Configuration references: [font](https://ghostty.org/docs/config/reference#font-family),
[theme](https://ghostty.org/docs/config/reference#theme),
[opacity](https://ghostty.org/docs/config/reference#background-opacity),
[cell opacity](https://ghostty.org/docs/config/reference#background-opacity-cells),
[working directory](https://ghostty.org/docs/config/reference#working-directory),
[window directory inheritance](https://ghostty.org/docs/config/reference#window-inherit-working-directory),
[copy on select](https://ghostty.org/docs/config/reference#copy-on-select),
[app-id](https://ghostty.org/docs/config/reference#class).
