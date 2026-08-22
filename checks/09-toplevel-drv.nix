{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  ok = builtins.seq thinkpad.config.system.build.toplevel.drvPath true
    && builtins.seq desktop.config.system.build.toplevel.drvPath true;
in
  c.runCheck "09-toplevel-drv" ok
