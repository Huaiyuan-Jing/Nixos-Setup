{pkgs, ...}: let
  topology = import ../mesh/topology.nix;
in {
  programs.niri.enable = true;
  programs.xwayland.enable = true;
  programs.fish.enable = true;
  programs.dconf.enable = true;
  programs.steam = {
    enable = true;
  };
  nixpkgs.overlays = [
    (final: prev: {
      steam = prev.steam.override {
        extraArgs = "-cef-disable-gpu-compositing";
      };
    })
  ];
  environment.systemPackages = with pkgs; [
    xwayland
    git
    qt6Packages.fcitx5-configtool
    xwayland-satellite
    sbctl
    brightnessctl
    pamixer
    imagemagick
    # jetbrains-mono
    pcsclite
    pcsc-tools
    yubikey-manager
    yubioath-flutter
  ];
  services.pcscd.enable = true;
  services.open-webui = {
    enable = true;
    host = "127.0.0.1";
    port = topology.ports.openwebui;
  };
  services.snapper = {
    snapshotInterval = "hourly";
    cleanupInterval = "1d";

    configs = {
      home = {
        SUBVOLUME = "/home";
        TIMELINE_CREATE = true;
        TIMELINE_CLEANUP = true;
        TIMELINE_LIMIT_HOURLY = "10";
        TIMELINE_LIMIT_DAILY = "7";
        TIMELINE_LIMIT_WEEKLY = "4";
        TIMELINE_LIMIT_MONTHLY = "12";
        TIMELINE_LIMIT_YEARLY = "0";
      };
    };
  };
}
