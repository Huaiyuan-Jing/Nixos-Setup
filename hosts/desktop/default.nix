# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  lib,
  pkgs,
  inputs,
  ...
}: {
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    inputs.aagl.nixosModules.default
  ];

  networking.hostName = "desktop";
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    configurationLimit = 10;
  };
  boot.initrd.luks.devices."luks-95ab918a-c407-4712-8385-c7ee3e3894d3".device = "/dev/disk/by-uuid/95ab918a-c407-4712-8385-c7ee3e3894d3";

  boot.initrd.luks.devices."luks-788e945c-8e63-44d5-826b-934661d84f6d".device = "/dev/disk/by-uuid/788e945c-8e63-44d5-826b-934661d84f6d";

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
        "Laptop" = {id = "3FX7RAW-OTZMRIF-DU3PGPJ-4MUCXIH-GA3F3WU-A27FEIL-LEEP6XL-2APH7QK";};
      };
      folders = {
        "Documents" = {
          id = "default";
          path = "/home/hyjing/Documents";
          devices = ["Laptop"];
          ignorePerms = true; # Enable file permission syncing
        };
        "Code" = {
          id = "ajz7t-ucwpu";
          path = "/home/hyjing/Code";
          devices = ["Laptop"];
          ignorePerms = true; # Enable file permission syncing
        };
        "Config" = {
          id = "skyop-3ukkc";
          path = "/home/hyjing/Config";
          devices = ["Laptop"];
          ignorePerms = true; # Enable file permission syncing
        };
        "CalibreLib" = {
          id = "wkcpg-nj4tv";
          path = "/home/hyjing/CalibreLib";
          devices = ["Laptop"];
          ignorePerms = true; # Enable file permission syncing
        };
      };
    };
  };
  programs.sleepy-launcher.enable = true;
  programs.honkers-railway-launcher.enable = true;
  services.ollama = {
    enable = true;
    package = pkgs.ollama-rocm;
    host = "100.87.13.45";
    environmentVariables = {
      OLLAMA_FLASH_ATTENTION = "1";
      OLLAMA_KV_CACHE_TYPE = "q4_0";
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_ORIGINS = "http://localhost:8080,http://127.0.0.1:8080";
      OLLAMA_NUM_CPU = "4";
    };
  };
  services.open-webui.environment.OLLAMA_BASE_URL = "http://127.0.0.1:11434";
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [11434];
}
