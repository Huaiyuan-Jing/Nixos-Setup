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
    extraCompatPackages = [pkgs.proton-cachyos-bin_x86_64_v3];
  };
  nixpkgs.overlays = [
    (final: prev: {
      steam = prev.steam.override {
        extraArgs = "-cef-disable-gpu-compositing";
      };
    })
  ];
  environment.systemPackages = with pkgs; [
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
  # nix-ld puts a loader at /lib64/ld-linux-x86-64.so.2 so generic glibc
  # binaries can exec. OpenCode (>= 2.3) runs agent shell commands under a
  # persistent daemon it unpacks to
  # ${XDG_CACHE_HOME:-~/.cache}/opencode/bin/opencode-pty/<version>/opencode-pty,
  # a glibc-only binary with that interpreter. Without a loader the server
  # retries the start on every command, then spawns the shell itself
  # ("process daemon unavailable" in the server log).
  # nix-ld's compiled-in default NIX_LD covers processes started before the
  # session variables existed. See modules/opencode/README.md.
  programs.nix-ld.enable = true;
  # Snapper stays configured for manual snapshots (`snapper create`, the
  # btrfs-assistant GUI), but no timeline snapshots are taken automatically on
  # any host. The hourly timer still fires and exits without doing work because
  # snapper skips configs with TIMELINE_CREATE=no; cleanup and the retention
  # limits keep pruning the snapshots that already exist.
  services.snapper = {
    configs = {
      home = {
        SUBVOLUME = "/home";
        TIMELINE_CREATE = false;
        TIMELINE_CLEANUP = true;
        TIMELINE_LIMIT_DAILY = "7";
        TIMELINE_LIMIT_WEEKLY = "4";
        TIMELINE_LIMIT_MONTHLY = "12";
        TIMELINE_LIMIT_YEARLY = "0";
      };
    };
  };
}
