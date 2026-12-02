# hosts/framework/default.nix
{
  inputs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ./encrypted-storage.nix
    inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3
    ../../modules/syncthing/pairing.nix
  ];

  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;

  services.fprintd.enable = true;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
}
