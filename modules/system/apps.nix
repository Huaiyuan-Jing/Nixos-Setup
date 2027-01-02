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
    # Speech Dispatcher uses eSpeak's built-in voices; skip MBROLA.
    (_: prev: {espeak-ng = prev.espeak-ng.override {mbrolaSupport = false;};})
    # 26.10 does not compile with libzen 0.4.42 (NixOS/nixpkgs#609535). 26.12 does;
    # delete this once nixos-unstable has it.
    (_: prev: {
      libmediainfo =
        if prev.libmediainfo.version != "26.10"
        then prev.libmediainfo
        else
          prev.libmediainfo.overrideAttrs (old: {
            postPatch =
              ''
                substituteInPlace ../../../Source/MediaInfo/{File__Analyze,Video/File_Ffv1}.cpp \
                  --replace-fail 'BS->BufferUnderRun' 'BS->BufferUnderRun()'
              ''
              + old.postPatch;
          });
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
  # Added for OpenCode, now removed. Check both hosts for other unpatched binaries first.
  programs.nix-ld.enable = true;
  services.snapper.configs.home = {
    SUBVOLUME = "/home";
    TIMELINE_CREATE = true;
    TIMELINE_CLEANUP = true;
    TIMELINE_LIMIT_HOURLY = "12";
    TIMELINE_LIMIT_DAILY = "7";
    TIMELINE_LIMIT_WEEKLY = "4";
    TIMELINE_LIMIT_MONTHLY = "3";
    TIMELINE_LIMIT_YEARLY = "0";
  };
}
