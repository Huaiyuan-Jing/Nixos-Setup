# hosts/laptop/default.nix
{
  pkgs,
  lib,
  ...
}: {
  imports = [./hardware-configuration.nix ../../modules/syncthing/pairing.nix];

  networking.hostName = "thinkpad";
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    configurationLimit = 10;
  };
  boot.initrd.systemd.enable = true;

  boot.initrd.luks.devices."luks-cdefac71-2d33-44c5-be1a-add61b405b38".device = "/dev/disk/by-uuid/cdefac71-2d33-44c5-be1a-add61b405b38";

  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  powerManagement.powertop.enable = true;

  services.open-webui.environment.OLLAMA_BASE_URL = "http://100.87.13.45:11434";

  syncthingPairing.peer = {
    name = "Desktop";
    id = "FBQMLJC-3TOWQ4Z-NJWZG6P-RKPZ6NY-FFYCHR6-UOJXBYT-GSOVQMX-TGHBWAU";
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
}
