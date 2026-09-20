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
  # Ternary-Bonsai 2 27B on PrismML's llama.cpp fork: all layers on the GPU,
  # q4_0 KV to fit the full 262k context in 16 GiB VRAM (ADR 0010 freed the
  # whole VRAM budget for this model by removing the other model server).
  services.llama-prism = {
    enable = true;
    model = "/home/hyjing/models/gguf/Ternary-Bonsai-2-27B-PQ2_0.gguf";
    host = mesh.hosts.desktop.tailnetIP;
    port = mesh.ports.llamaPrism;
  };
  securityExposure.tailnetTCPPorts = [mesh.ports.ssh mesh.ports.llamaPrism];
}
