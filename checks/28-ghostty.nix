{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  # Niri is linked out-of-store, so inspect the same source that it loads.
  keybinds = builtins.readFile ../modules/niri/niri/cfg/keybinds.kdl;
  niriConfig = builtins.readFile ../modules/niri/niri/config.kdl;
  desktopOk =
    lib.assertMsg (lib.hasInfix ''hotkey-overlay-title="Open Terminal: Ghostty" { spawn "ghostty"; }'' keybinds
      && !(lib.hasInfix ''spawn "kitty"'' keybinds))
    "Niri's terminal shortcut must launch Ghostty, not Kitty"
    && lib.assertMsg (lib.hasInfix ''match app-id="^com\\.mitchellh\\.ghostty$"'' niriConfig
      && lib.hasInfix "default-column-width { proportion 0.8; }" niriConfig
      && !(lib.hasInfix ''app-id="kitty"'' niriConfig))
    "Niri must apply the terminal width rule to Ghostty's app-id";
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    terminal = hm.programs.ghostty;
    packages = hm.home.packages ++ host.config.environment.systemPackages;
  in
    lib.assertMsg terminal.enable "${name}: the shared Ghostty terminal must be enabled"
    && lib.assertMsg (terminal.package.drvPath
      == host.pkgs.ghostty.drvPath
      && lib.any (p: p.drvPath == terminal.package.drvPath) hm.home.packages)
    "${name}: Home Manager must install Ghostty from locked nixpkgs"
    && lib.assertMsg (lib.all (p: lib.getName p != "kitty") packages
      && !hm.programs.kitty.enable
      && !(lib.any (p: p == "kitty" || lib.hasPrefix "kitty/" p) (lib.attrNames hm.xdg.configFile)))
    "${name}: Kitty must no longer be installed or configured"
    # The key-value format normalizes scalar settings to lists for duplicate keys.
    && lib.assertMsg ((terminal.settings.font-family or [])
      == ["JetBrainsMono Nerd Font"]
      && (terminal.settings.theme or []) == ["Everforest Dark Hard"]
      && (terminal.settings.background-opacity or []) == [0.95]
      && (terminal.settings.background-opacity-cells or []) == [true])
    "${name}: Ghostty must use the shared icon font, Everforest Dark Hard and 95% background opacity, including OpenCode's painted cells"
    && lib.assertMsg ((terminal.settings.working-directory or [])
      == ["home"]
      && (terminal.settings.window-inherit-working-directory or []) == [false])
    "${name}: new Ghostty windows must start at home instead of inheriting a project directory"
    && lib.assertMsg (hm.xdg.configFile."ghostty/config".enable or false)
    "${name}: Ghostty configuration must be managed declaratively";
in
  (c.mkHostCheck "28-ghostty" assertHost (lib.attrValues hosts)).overrideAttrs (old: {
    ok = old.ok && desktopOk;
    buildCommand = ''
      export HOME="$TMPDIR/home"
      export XDG_CONFIG_HOME="$HOME/.config"
      export XDG_CACHE_HOME="$HOME/.cache"
      mkdir -p "$XDG_CONFIG_HOME/ghostty" "$XDG_CACHE_HOME"
      ${lib.concatMapStringsSep "\n" (host: let
        hm = host.config.home-manager.users.hyjing;
        ghostty = lib.getExe hm.programs.ghostty.package;
      in ''
        echo "Validating Ghostty for ${host.config.networking.hostName}"
        ${ghostty} --version
        ${ghostty} +validate-config --config-file=${hm.xdg.configFile."ghostty/config".source}
        # show-config reads the standard path and resolves "home" to a path.
        install -m644 ${hm.xdg.configFile."ghostty/config".source} "$XDG_CONFIG_HOME/ghostty/config"
        ${ghostty} +show-config > parsed-config
        ${pkgs.gnugrep}/bin/grep -E '^working-directory = /' parsed-config
        ${pkgs.gnugrep}/bin/grep -Fx 'window-inherit-working-directory = false' parsed-config
      '') (lib.attrValues hosts)}
      touch "$out"
    '';
  })
