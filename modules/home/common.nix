{
  inputs,
  pkgs,
  ...
}: {
  imports = [
    ../calibre/calibre.nix
    ../gpg/gpg.nix
    ../niri/niri.nix
    ../zsh/zsh.nix
    ../fastfetch/fastfetch.nix
    ../ghostty/ghostty.nix
    ../nixvim/nixvim.nix
    ../yazi/yazi.nix
    ../swayidle/swayidle.nix
    ../easyeffects/easyeffects.nix
    ../opencode/opencode.nix
  ];
  home.stateVersion = "24.11";

  home.packages = with pkgs; [
    wl-clipboard
    btop-rocm
    # Archive backends for the zsh `extract`/`x` plugin
    # (modules/zsh/zsh.nix). Every branch of the pinned Oh My Zsh plugin
    # must find its command on PATH.
    p7zip # 7za: .7z
    unrar # .rar
    unzip # .zip and Java/Python/browser packages
    cabextract # .cab / .exe
    rpm # rpm2cpio: .rpm
    lzip # .lz / .tar.lz
    lz4 # .lz4 / .tar.lz4
    lrzip # lrzuntar, lrunzip: .lrz / .tar.lrz
    zpaq # .zpaq
    qpdf # zlib-flate: .zlib
    binutils-unwrapped # ar: .deb
    gnutar
    gzip # also uncompress: .Z
    bzip2
    xz # also lzcat/unlzma: .xz/.lzma/.tar.xz
    zstd # also zstdcat/unzstd: .zst/.tar.zst
    cpio # .cpio
    # Optional parallel compressors the plugin prefers when available.
    pigz
    pbzip2
    pixz
    inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default
    signal-desktop
    sshfs
    tree
    zellij
    tor-browser
    obsidian
    prismlauncher
    lutris
    libreoffice
    # opencode2 is the only OpenCode CLI; `opencode`/`oc` are zsh wrappers
    # (modules/zsh/zshrc.zsh). See modules/opencode/opencode.nix.
    # Node.js for the archify opencode skill CLI (modules/opencode/opencode.nix)
    nodejs
    # Python for ad-hoc scripts.
    python3
    rtk
    inputs.bypy-nix.packages.${pkgs.stdenv.hostPlatform.system}.default
    aria2
    jujutsu
    librewolf
    thunderbird-bin
    btrfs-assistant
  ];

  home.sessionVariables.BROWSER = "helium";

  xdg.configFile."mimeapps.list".text = ''
    [Default Applications]
    x-scheme-handler/http=helium.desktop
    x-scheme-handler/https=helium.desktop
    text/html=helium.desktop
    application/xhtml+xml=helium.desktop
    application/pdf=helium.desktop

    [Added Associations]
    application/pdf=helium.desktop;
  '';
  xdg.configFile."mimeapps.list".force = true;

  programs.noctalia.enable = true;
  programs.home-manager.enable = true;
  programs.password-store = {
    enable = true;
    settings = {};
  };
}
