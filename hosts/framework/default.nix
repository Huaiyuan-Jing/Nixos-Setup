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
    ../../modules/syncthing/pairing.nix
  ];

  securityExposure.tailnetTCPPorts = [mesh.ports.ssh mesh.ports.ollama];
}
