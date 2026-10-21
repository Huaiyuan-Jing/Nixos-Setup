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
  # Fixed upstream in NixOS/nixpkgs@e81ffa28fd6; drop this override once the
  # pinned nixpkgs (through chaotic) contains that commit.
  boot.kernelPackages = lib.mkForce (
    inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-lto.extend
      (_self: super: {
        framework-laptop-kmod = super.framework-laptop-kmod.overrideAttrs (old: {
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
