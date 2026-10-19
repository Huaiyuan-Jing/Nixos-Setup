{
  lib,
  pkgs,
  inputs,
  ...
}: {
  # Use Chaotic's own package set unchanged to retain binary-cache identity.
  # Hosts default to generic x86-64; desktop selects the cached Zen 4 variant.
  # https://github.com/chaotic-cx/nyx#cachyos-notes
  boot.kernelPackages = lib.mkDefault inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-lto;
}
