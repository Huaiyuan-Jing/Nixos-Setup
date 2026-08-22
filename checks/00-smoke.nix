{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  ok = builtins.all (name: hosts.${name}.config.networking.hostName == name) (builtins.attrNames hosts);
in
  c.runCheck "00-smoke" ok
