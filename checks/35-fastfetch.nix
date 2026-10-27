# Shared reference-style layout, native NixOS logo, and shell integration.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  source = ../modules/fastfetch/config.jsonc;
  theme = builtins.fromJSON (builtins.readFile source);
  zshrc = builtins.readFile ../modules/zsh/zshrc.zsh;
  module = type:
    lib.findFirst (m: builtins.isAttrs m && m.type == type)
    (throw "Fastfetch theme is missing ${type}") theme.modules;
  structure =
    lib.assertMsg (lib.hasInfix "  fastfetch\n" zshrc && !(lib.hasInfix "fastfetch --logo" zshrc))
    "Zsh must start Fastfetch without overriding its shared logo"
    && lib.assertMsg (theme.logo.type == "builtin" && theme.logo.source == "nixos")
    "Fastfetch must use its built-in nixos logo"
    && lib.assertMsg (theme.logo.color == {
      "1" = "magenta";
      "2" = "blue";
      "3" = "cyan";
      "4" = "green";
      "5" = "black";
      "6" = "white";
      "7" = "red";
    })
    "Fastfetch must keep the original multicolor logo palette"
    && lib.assertMsg ((module "os").keyColor == "green" && (module "cpu").keyColor == "blue" && (module "display").keyColor == "yellow")
    "Fastfetch must keep the green/blue/yellow information groups"
    && lib.assertMsg ((module "os").key == "╭─{icon}" && (module "uptime").key == "╰─{icon}" && (module "terminal").key == "╰─{icon}")
    "Fastfetch groups must use the reference's tree-style icon keys"
    && lib.assertMsg (lib.hasInfix "{percentage-bar}" (module "memory").format && lib.hasInfix "{percentage-bar}" (module "swap").format && lib.hasInfix "{size-percentage-bar}" (module "disk").format)
    "Fastfetch must show memory, swap and disk usage bars"
    && lib.assertMsg (((module "gpu").hideType or null) == null)
    "Fastfetch must not hide the Framework's integrated GPU"
    && lib.assertMsg (builtins.all (m: !builtins.isAttrs m || !(builtins.elem m.type ["command" "custom" "publicip"])) theme.modules)
    "Fastfetch must not add banners, shell commands or public-IP requests"
    && lib.assertMsg ((builtins.head (lib.reverseList theme.modules)).type == "colors")
    "Fastfetch must end with the color palette, not a banner";
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
  in
    lib.assertMsg (lib.any (p: lib.getName p == "fastfetch") home.home.packages)
    "${name}: Fastfetch must be installed"
    && lib.assertMsg (builtins.readFile home.xdg.configFile."fastfetch/config.jsonc".source == builtins.readFile source)
    "${name}: Home Manager must deploy the shared Fastfetch theme";
in
  (c.mkHostCheck "35-fastfetch" assertHost (lib.attrValues hosts)).overrideAttrs (old: {
    ok = old.ok && structure;
    buildCommand = ''
      export HOME="$TMPDIR/home"
      export XDG_CONFIG_HOME="$HOME/.config"
      mkdir -p "$XDG_CONFIG_HOME"
      # The sandbox has no /etc/os-release or desktop session. Keep detection to
      # safe modules, without overriding their configured keys or formats.
      ${pkgs.fastfetch}/bin/fastfetch --config ${source} --logo none --pipe true \
        --structure title:kernel:memory --show-errors > rendered.txt
      cat rendered.txt
      ${pkgs.gnugrep}/bin/grep -F '├─' rendered.txt
      ${pkgs.gnugrep}/bin/grep -F '[ ' rendered.txt
      if ${pkgs.gnugrep}/bin/grep -E 'Could not|Failed|Unknown|Error|\{(icon|percentage-bar|used|total)\}' rendered.txt; then
        echo 'Fastfetch failed to render the configured keys or formats' >&2
        exit 1
      fi
      touch "$out"
    '';
  })
