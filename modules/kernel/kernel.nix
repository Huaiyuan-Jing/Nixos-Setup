{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  chaoticPkgs = inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  cfg = config.kernelVariant;
in {
  options.kernelVariant = lib.mkOption {
    type = lib.types.enum ["cachyos-lto" "cachyos-lto-znver4"];
    description = ''
      Prebuilt cachyos kernel variant for this host, fetched from the nyx cache.
      cachyos-lto: generic x86-64-v1 build, clang ThinLTO (nyx caches no Intel march variant).
      cachyos-lto-znver4: ZEN4 march (the highest cached AMD variant; znver4 binaries run on Zen 5).
    '';
  };
  config.boot.kernelPackages =
    chaoticPkgs."linuxPackages_${cfg}" // {recurseForDerivations = false;};
}
