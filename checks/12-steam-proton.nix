{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  hasV3Proton = host: let
    want = host.pkgs.proton-cachyos_x86_64_v3;
    got = host.config.programs.steam.extraCompatPackages;
  in
    lib.assertMsg (lib.any (p: p.drvPath == want.drvPath) got)
    "${host.config.networking.hostName}: steam is missing the cached proton-cachyos_x86_64_v3 compat tool";
  ok = builtins.all hasV3Proton (lib.attrValues hosts);
in
  c.runCheck "12-steam-proton" ok
