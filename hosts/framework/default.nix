# hosts/framework/default.nix
{
  inputs,
  lib,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ./encrypted-storage.nix
    inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
    ../../modules/syncthing/pairing.nix
  ];

  # Protect the fresh install from sending local changes during recovery.
  services.syncthing.settings.folders = {
    Documents.type = "receiveonly";
    Code.type = "receiveonly";
    CalibreLib.type = "receiveonly";
  };
  # Keep the installer generation available while validating the migration.
  nix.gc.automatic = lib.mkForce false;

  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;

  services.fprintd.enable = true;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
}
