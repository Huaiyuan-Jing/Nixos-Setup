# hosts/laptop/default.nix
{
  pkgs,
  lib,
  ...
}: {
  imports = [./hardware-configuration.nix];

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

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  services.syncthing = {
    enable = true;
    user = "hyjing";
    group = "users";
    dataDir = "/home/hyjing";
    openDefaultPorts = true; # Open ports in the firewall for Syncthing. (NOTE: this will not open syncthing gui port)
    settings = {
      gui = {
        user = "hyjing";
        address = "127.0.0.1:8384";
      };
      devices = {
        "Desktop" = {id = "FBQMLJC-3TOWQ4Z-NJWZG6P-RKPZ6NY-FFYCHR6-UOJXBYT-GSOVQMX-TGHBWAU";};
      };
      folders = {
        "Documents" = {
          id = "default";
          path = "/home/hyjing/Documents";
          devices = ["Desktop"];
          ignorePerms = true; # Enable file permission syncing
        };
        "Code" = {
          id = "ajz7t-ucwpu";
          path = "/home/hyjing/Code";
          devices = ["Desktop"];
          ignorePerms = true; # Enable file permission syncing
        };
        "Config" = {
          id = "skyop-3ukkc";
          path = "/home/hyjing/Config";
          devices = ["Desktop"];
          ignorePerms = true; # Enable file permission syncing
        };
        "CalibreLib" = {
          id = "wkcpg-nj4tv";
          path = "/home/hyjing/CalibreLib";
          devices = ["Desktop"];
          ignorePerms = true; # Enable file permission syncing
        };
      };
    };
  };
}
