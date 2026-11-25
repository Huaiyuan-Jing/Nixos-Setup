{pkgs, ...}: {
  programs.niri.enable = true;
  programs.xwayland.enable = true;
  programs.zsh = {
    enable = true;
    # Home Manager owns completion (compinit) in ~/.zshrc; avoid running it
    # twice, and skip the NixOS default SUSE prompt so the Fish-like prompt
    # from modules/zsh/zshrc.zsh is the only one.
    enableGlobalCompInit = false;
    promptInit = "";
  };
  programs.dconf.enable = true;
  programs.steam = {
    enable = true;
    # CachyOS's x86-64-v3-compiled Proton build, cached by chaotic-nyx.
    #
    # Built from the canonical `proton-cachyos-bin_edge` instead of chaotic's
    # `proton-cachyos-bin_x86_64_v3`: upstream defines that package as
    # `final.proton-cachyos.override { ... }`, i.e. through the renamed
    # `proton-cachyos` attribute, so using it prints a rename warning on every
    # evaluation. Re-pointing `proton-cachyos` in an overlay does not help:
    # chaotic's default `onTopOf = "flake-nixpkgs"` computes its packages in a
    # separate nixpkgs instance that our overlays never reach.
    #
    # The arguments below are copied verbatim from that upstream definition, so
    # the derivation - and therefore the binary-cache hit - is identical. Drop
    # this block and use `[pkgs.proton-cachyos-bin_x86_64_v3]` once
    # `nix eval --raw '.#nixosConfigurations.framework.pkgs.proton-cachyos-bin_x86_64_v3.drvPath'`
    # stops printing the warning (i.e. upstream fixed its definition).
    extraCompatPackages = [
      (pkgs.proton-cachyos-bin_edge.override {
        toolTitle = "Proton-CachyOS x86-64-v3";
        toolArch = "x86_64_v3";
        tarballSuffix = "-x86_64_v3.tar.xz";
        manifestFilename = "cachyos-v3-manifest.json";
      })
    ];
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
  # Snapper stays configured for manual snapshots (`snapper create`, the
  # btrfs-assistant GUI), but no timeline snapshots are taken automatically on
  # any host. The hourly timer still fires and exits without doing work because
  # snapper skips configs with TIMELINE_CREATE=no; cleanup and the retention
  # limits keep pruning the snapshots that already exist.
  services.snapper = {
    snapshotInterval = "hourly";
    cleanupInterval = "1d";

    configs = {
      home = {
        SUBVOLUME = "/home";
        TIMELINE_CREATE = false;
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
