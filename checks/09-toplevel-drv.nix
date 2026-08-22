{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  ok = builtins.all (h: builtins.seq h.config.system.build.toplevel.drvPath true) (lib.attrValues hosts);
in
  c.runCheck "09-toplevel-drv" ok
