{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  chaoticV3 = inputs.chaotic.legacyPackages.x86_64-linux.proton-cachyos_x86_64_v3;
  hasV3Proton = host: let
    got = host.config.programs.steam.extraCompatPackages;
  in
    lib.assertMsg (lib.any (p: p.drvPath == chaoticV3.drvPath) got)
    "${host.config.networking.hostName}: steam's compat tools do not include the cached proton-cachyos_x86_64_v3 build (${chaoticV3.drvPath})";
  ok =
    lib.assertMsg (lib.strings.hasInfix "x86_64_v3" chaoticV3.src.name)
    "chaotic's proton-cachyos_x86_64_v3 no longer points at the v3 tarball (src: ${chaoticV3.src.name})"
    && builtins.all hasV3Proton (lib.attrValues hosts);
in
  c.runCheck "12-steam-proton" ok
