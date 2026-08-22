{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name:
    lib.assertMsg ((host.config.services.syncthing.settings.gui.address or "") == "127.0.0.1:8384")
    "${name}: syncthing GUI not bound to loopback";
in
  c.mkHostCheck "06-syncthing-gui" assertHost [thinkpad desktop]
