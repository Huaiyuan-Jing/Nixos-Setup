{pkgs, ...}: {
  programs.niri.enable = true;
  programs.xwayland.enable = true;
  programs.fish.enable = true;
  programs.dconf.enable = true;
  programs.steam = {
    enable = true;
    # CachyOS's x86-64-v3-compiled Proton build, cached by chaotic-nyx.
    extraCompatPackages = [pkgs.proton-cachyos_x86_64_v3];
  };
  nixpkgs.overlays = [
    (final: prev: {
      steam = prev.steam.override {
        extraArgs = "-cef-disable-gpu-compositing";
      };
      piliplus = final.callPackage ../../pkgs/piliplus/package.nix {};
      # mistral-vibe: the nixpkgs build runs the upstream pytest suite as an
      # install check. A handful of Textual-UI tests with ~2s timing deadlines
      # flake under xdist parallel load (`-n auto` = 12 workers here), randomly
      # breaking `nixos-rebuild switch`. Known upstream (open):
      # https://github.com/mistralai/mistral-vibe/issues/975
      # Skip the check in our builds (suite still runs in nixpkgs/upstream CI).
      # NOTE: `doInstallCheck = false` (the workaround suggested in #975) does
      # NOT stop the pytest phase in this nixpkgs rev -- it runs as a dist-phase
      # hook gated by doCheck.
      mistral-vibe = prev.mistral-vibe.overridePythonAttrs (old: {
        doCheck = false;
      });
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
