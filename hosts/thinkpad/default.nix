# hosts/laptop/default.nix
{
  pkgs,
  lib,
  ...
}: let
  mesh = import ../../modules/mesh/mesh.nix;
in {
  imports = [./hardware-configuration.nix ../../modules/syncthing/pairing.nix];

  boot.initrd.systemd.enable = true;

  boot.initrd.luks.devices."luks-cdefac71-2d33-44c5-be1a-add61b405b38".device = "/dev/disk/by-uuid/cdefac71-2d33-44c5-be1a-add61b405b38";

  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;

  services.open-webui.environment.OLLAMA_BASE_URL = "http://${mesh.hosts.desktop.tailnetIP}:${toString mesh.ports.ollama}";

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # Alder Lake: no Intel march variant is cached; lto is the best prebuilt available.
  kernelVariant = "cachyos-lto";
}
