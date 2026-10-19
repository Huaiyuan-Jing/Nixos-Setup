{
  pkgs,
  inputs,
  ...
}: {
  # Use Chaotic's own package set unchanged to retain binary-cache identity.
  # The generic x86-64 build supports both Intel Framework and AMD desktop.
  # https://github.com/chaotic-cx/nyx#cachyos-notes
  boot.kernelPackages = inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-lto;
}
