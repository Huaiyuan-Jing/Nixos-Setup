# hosts/laptop/default.nix
{
  pkgs,
  lib,
  ...
}: let
  topology = import ../../modules/mesh/topology.nix;
in {
  imports = [./hardware-configuration.nix ../../modules/syncthing/pairing.nix];

  boot.initrd.systemd.enable = true;

  boot.initrd.luks.devices."luks-cdefac71-2d33-44c5-be1a-add61b405b38".device = "/dev/disk/by-uuid/cdefac71-2d33-44c5-be1a-add61b405b38";

  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;

  services.open-webui.environment.OLLAMA_BASE_URL = "http://${topology.desktopTailnetIP}:${toString topology.ports.ollama}";

  syncthingPairing.peer = {
    name = "Desktop";
    id = "FBQMLJC-3TOWQ4Z-NJWZG6P-RKPZ6NY-FFYCHR6-UOJXBYT-GSOVQMX-TGHBWAU";
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
}
