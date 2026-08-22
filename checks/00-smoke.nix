{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  ok = lib.assertMsg (thinkpad.config.networking.hostName == "thinkpad") "smoke: thinkpad hostName mismatch"
    && lib.assertMsg (desktop.config.networking.hostName == "desktop") "smoke: desktop hostName mismatch";
in
  c.runCheck "00-smoke" ok
