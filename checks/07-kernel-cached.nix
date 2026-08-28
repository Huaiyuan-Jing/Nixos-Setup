{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  chaoticPkgs = inputs.chaotic.legacyPackages.x86_64-linux;
  isCachedFor = host: let
    variant = host.config.kernelVariant;
    expected = chaoticPkgs."linuxPackages_${variant}";
    actual = host.config.boot.kernelPackages.kernel;
  in
    lib.assertMsg (actual.drvPath == expected.kernel.drvPath)
    "${host.config.networking.hostName}: kernel for ${variant} is not the cached chaotic derivation (${actual.drvPath} != ${expected.kernel.drvPath})";
  ok = builtins.all isCachedFor (lib.attrValues hosts);
in
  c.runCheck "07-kernel-cached" ok
