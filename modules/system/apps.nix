{pkgs, ...}: {
  imports = [./thunar.nix ./game-launchers.nix];

  programs.niri.enable = true;
  programs.xwayland.enable = true;
  programs.zsh = {
    enable = true;
    # Home Manager owns compinit and the prompt.
    enableGlobalCompInit = false;
    promptInit = "";
  };
  programs.dconf.enable = true;
  programs.steam = {
    enable = true;
    extraCompatPackages = [pkgs.proton-cachyos-bin_x86_64_v3];
  };
  nixpkgs.overlays = [
    # Speech Dispatcher and Calibre share eSpeak; keep its built-in voices.
    (_: prev: {espeak-ng = prev.espeak-ng.override {mbrolaSupport = false;};})
    (_: prev: {
      steam = prev.steam.override {
        extraArgs = "-cef-disable-gpu-compositing";
      };
    })
  ];
  virtualisation.docker.rootless = {
    enable = true;
    setSocketVariable = true;
  };
  environment.systemPackages = with pkgs; [
    openconnect
    docker-compose
    git
    qt6Packages.fcitx5-configtool
    xwayland-satellite
    sbctl
    brightnessctl
    pamixer
    imagemagick
    pcsclite
    pcsc-tools
    yubikey-manager
    yubioath-flutter
  ];
  services.pcscd.enable = true;
  # OpenCode's unpacked PTY daemon expects a conventional glibc loader.
  programs.nix-ld.enable = true;
  # Manual snapshots only; keep pruning older timeline snapshots.
  services.snapper.configs.home = {
    SUBVOLUME = "/home";
    TIMELINE_CREATE = false;
    TIMELINE_CLEANUP = true;
    TIMELINE_LIMIT_DAILY = "7";
    TIMELINE_LIMIT_WEEKLY = "4";
    TIMELINE_LIMIT_MONTHLY = "12";
    TIMELINE_LIMIT_YEARLY = "0";
  };
}
