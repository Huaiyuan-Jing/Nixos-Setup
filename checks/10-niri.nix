{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name:
    lib.assertMsg (builtins.hasAttr "niri" host.config.home-manager.users.hyjing.xdg.configFile) "${name}: niri config not managed";
in
  c.mkHostCheck "10-niri" assertHost [thinkpad desktop]
