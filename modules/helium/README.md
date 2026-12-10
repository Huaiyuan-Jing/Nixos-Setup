# Helium

Helium is the default browser on both hosts. `modules/helium/helium.nix`,
imported by `modules/home/common.nix`, owns:

- the Helium package from the `helium` flake input
  (`schembriaiden/helium-browser-nix-flake`; nixpkgs has no package),
- `BROWSER=helium`,
- the browser MIME list (`helium.mimeTypes`: HTTP/HTTPS, HTML/XHTML, PDF).

`modules/home/common.nix` is the only `mimeapps.list` writer. It maps that list
to `helium.desktop`, adds `application/pdf=helium.desktop;` under Added
Associations (Helium's desktop entry advertises HTML/XHTML/XML/HTTP/HTTPS but
not PDF; Chromium's built-in viewer opens it) and keeps the
`application/xspf+xml` fallback on the browser. Niri's `Mod+B` spawns `helium`.

Profile, extensions and settings are runtime state under `~/.config/net.imput.helium/`,
per host and not in the repo. No UI-scale override is declared: Chromium on
Wayland follows niri's output `scale`. LibreWolf stays installed as a secondary
browser (`modules/librewolf/README.md`).

## Verification

Without switching:

```bash
nix eval --raw '.#nixosConfigurations.desktop.config.home-manager.users.hyjing.home.sessionVariables.BROWSER'
nix eval --raw '.#nixosConfigurations.desktop.config.home-manager.users.hyjing.xdg.configFile."mimeapps.list".text' | grep helium
```

After switching a host: `xdg-settings get default-web-browser` and
`gio mime application/pdf` → `helium.desktop`. `BROWSER` updates in new login
sessions.
