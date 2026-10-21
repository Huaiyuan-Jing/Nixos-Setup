# hosts/framework/default.nix
{
  lib,
  pkgs,
  inputs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
    ../../modules/syncthing/pairing.nix
  ];

  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;

  services.fprintd.enable = true;

  # Same cached CachyOS kernel as modules/kernel/kernel.nix, with
  # framework-laptop-kmod patched to install through Kbuild's modules_install.
  #
  # nixpkgs #571181 made out-of-tree modules ship a per-module signing
  # certificate (`<module>.ko.cer`) produced by kmodigest, and the modules
  # aggregator concatenates those certificates. The old framework-laptop-kmod
  # installed the module by hand, so it shipped no certificate and the build
  # died with `cat: extra/framework_laptop.ko.cer: No such file or directory`.
  # Fixed upstream in NixOS/nixpkgs@e81ffa28fd6. As soon as the pinned
  # nixpkgs carries that commit this override throws instead of silently
  # following the old install path: delete the whole boot.kernelPackages
  # block below, then rebuild.
  boot.kernelPackages = lib.mkForce (
    inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-lto.extend
      (_self: super: {
        framework-laptop-kmod =
          if super.framework-laptop-kmod ? installTargets then
            throw ''
              framework-laptop-kmod now installs through Kbuild modules_install
              (upstream NixOS/nixpkgs@e81ffa28fd6 has reached the pinned nixpkgs).
              Remove the boot.kernelPackages override in hosts/framework/default.nix. ''
          else
            super.framework-laptop-kmod.overrideAttrs (old: {
              makeFlags = (old.makeFlags or []) ++ [
                "INSTALL_MOD_PATH=${placeholder "out"}"
                "INSTALL_MOD_DIR=extra"
                "DEPMOD=true"
              ];
              installTargets = ["modules_install"];
              installPhase = null;
            });
      })
  );

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
}
