# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  lib,
  pkgs,
  inputs,
  ...
}: let
  mesh = import ../../modules/mesh/mesh.nix;
in {
  imports = [
    # Include the results of the hardware scan.
    ./hardware-configuration.nix
    inputs.aagl.nixosModules.default
    ../../modules/syncthing/pairing.nix
  ];

  boot.initrd.luks.devices."luks-95ab918a-c407-4712-8385-c7ee3e3894d3".device = "/dev/disk/by-uuid/95ab918a-c407-4712-8385-c7ee3e3894d3";

  boot.initrd.luks.devices."luks-788e945c-8e63-44d5-826b-934661d84f6d".device = "/dev/disk/by-uuid/788e945c-8e63-44d5-826b-934661d84f6d";

  programs.sleepy-launcher.enable = true;
  programs.honkers-railway-launcher.enable = true;
  services.ollama = {
    enable = true;
    package = pkgs.ollama-rocm;
    host = mesh.hosts.desktop.tailnetIP;
    environmentVariables = {
      OLLAMA_FLASH_ATTENTION = "1";
      OLLAMA_KV_CACHE_TYPE = "q4_0";
      OLLAMA_NUM_PARALLEL = "1";
      OLLAMA_ORIGINS = "http://localhost:${toString mesh.ports.openwebui},http://127.0.0.1:${toString mesh.ports.openwebui}";
      OLLAMA_NUM_CPU = "4";
    };
  };
  services.open-webui.environment.OLLAMA_BASE_URL = "http://127.0.0.1:${toString mesh.ports.ollama}";
  securityExposure.tailnetTCPPorts = [mesh.ports.ssh mesh.ports.ollama];

  # Zen 5: znver4 is the highest cached variant; znver4 binaries run on Zen 5.
  kernelVariant = "cachyos-lto-znver4";
}
