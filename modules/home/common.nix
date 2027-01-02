{inputs, pkgs, ...}: {
  imports = [
    ./repository.nix
    ./mime-apps.nix
    ../niri/niri.nix
    ../zsh/zsh.nix
    ./desktop.nix
    ../nixvim/nixvim.nix
    ./yazi.nix
    ../agents
    ../opencode/opencode.nix
    ../pi/pi.nix
  ];
  home.stateVersion = "24.11";

  home.packages = with pkgs; [
    wl-clipboard
    btop-rocm
    file-roller
    # Archive backends for the Zsh extract plugin.
    p7zip unrar unzip cabextract rpm lzip lz4 lrzip zpaq
    qpdf binutils-unwrapped # zlib-flate, ar
    gnutar gzip bzip2 xz zstd cpio pigz pbzip2 pixz

    signal-desktop
    sshfs
    tree
    zellij
    obsidian
    prismlauncher
    lutris
    libreoffice
    foliate # Reader for books opened from Citadel
    claude-code
    codex
    bubblewrap
    (pkgs.callPackage ./stably-orca.nix {})
    nodejs # Plugin tests in scripts/check.sh
    python3
    rtk
    inputs.bypy-nix.packages.${pkgs.stdenv.hostPlatform.system}.default
    aria2
    jujutsu
    gh
    railway
    thunderbird-bin
    btrfs-assistant
  ];

  # Resolve gh through PATH so upgrades cannot leave a stale store path.
  xdg.configFile."git/config".text = ''
    [credential "https://github.com"]
      helper =
      helper = !gh auth git-credential
    [credential "https://gist.github.com"]
      helper =
      helper = !gh auth git-credential
  '';

  programs.home-manager.enable = true;
  programs.password-store.enable = true;
  programs.password-store.settings = {}; # Use ~/.password-store even with the legacy home.stateVersion.
  programs.gpg.enable = true;
  services.gpg-agent = {
    enable = true;
    pinentry.package = pkgs.pinentry-gnome3;
    defaultCacheTtl = 3600;
  };
}
