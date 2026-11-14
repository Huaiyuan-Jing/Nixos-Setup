{
  inputs,
  lib,
  pkgs,
  ...
}: let
  # Prism Launcher advertises application/zip (modpack import), so without an
  # explicit default the file manager hands every .zip to the Minecraft
  # launcher. Route archive formats to the archive manager instead; Prism keeps
  # `.mrpack` (application/x-modrinth-modpack+zip) and its URL schemes.
  archiveManager = "org.gnome.FileRoller.desktop";
  archiveMimeTypes = [
    "application/zip"
    "application/x-zip"
    "application/x-zip-compressed"
    "application/x-7z-compressed"
    "application/x-7z-compressed-tar"
    "application/vnd.rar"
    "application/x-rar"
    "application/x-rar-compressed"
    "application/x-tar"
    "application/x-gtar"
    "application/x-tarz"
    "application/x-compressed-tar"
    "application/gzip"
    "application/x-gzip"
    "application/bzip2"
    "application/x-bzip"
    "application/x-bzip2"
    "application/x-bzip-compressed-tar"
    "application/x-bzip2-compressed-tar"
    "application/x-bzip1"
    "application/x-bzip1-compressed-tar"
    "application/x-bzip3"
    "application/x-bzip3-compressed-tar"
    "application/x-bzip-brotli-tar"
    "application/x-brotli"
    "application/x-xz"
    "application/x-xz-compressed-tar"
    "application/zstd"
    "application/x-zstd-compressed-tar"
    "application/x-lz4"
    "application/x-lz4-compressed-tar"
    "application/x-lzip"
    "application/x-lzip-compressed-tar"
    "application/x-lzma"
    "application/x-lzma-compressed-tar"
    "application/x-lrzip"
    "application/x-lrzip-compressed-tar"
    "application/x-lzop"
    "application/x-compress"
    "application/x-cpio"
    "application/x-archive"
    "application/x-ar"
    "application/x-cabinet"
    "application/vnd.ms-cab-compressed"
    "application/x-lha"
    "application/x-lhz"
    "application/x-zoo"
    "application/x-ace"
    "application/x-alz"
    "application/x-arj"
    "application/x-rzip"
    "application/x-rzip-compressed-tar"
    "application/x-tzo"
    "application/x-stuffit"
    "application/x-xar"
  ];
  browserMimeTypes = [
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "text/html"
    "application/xhtml+xml"
    "application/pdf"
  ];
  textMimeTypes = import ../nixvim/mime-types.nix;
  # Preserve these four measured legacy text/XML fallbacks when their parents
  # move to Neovim. Added Associations advertises support that the existing
  # Calibre/LibreWolf desktop entries previously supplied only through inheritance.
  preservedFallbackHandlers = {
    "text/richtext" = "calibre-ebook-viewer.desktop";
    "text/enriched" = "calibre-ebook-viewer.desktop";
    "application/vnd.apple.mpegurl" = "calibre-ebook-viewer.desktop";
    "application/xspf+xml" = "librewolf.desktop";
  };
in {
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
    # GUI archive manager for double-click/XDG associations (mimeapps.list).
    file-roller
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
    # Horizon launcher; the pinned flake input compiles it and its FHS
    # runtime. Updates arrive through flake.lock, not the in-app updater.
    inputs.horizon.packages.${pkgs.stdenv.hostPlatform.system}.default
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

  home.sessionVariables.BROWSER = "librewolf";

  xdg.configFile."mimeapps.list".text = ''
    [Default Applications]
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=${archiveManager}") archiveMimeTypes}
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=librewolf.desktop") browserMimeTypes}
    ${lib.concatMapStringsSep "\n" (mime: "${mime}=nvim.desktop") textMimeTypes}
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (mime: handler: "${mime}=${handler}") preservedFallbackHandlers)}

    [Added Associations]
    application/pdf=librewolf.desktop;
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (mime: handler: "${mime}=${handler};") preservedFallbackHandlers)}
  '';
  xdg.configFile."mimeapps.list".force = true;

  programs.noctalia.enable = true;
  programs.home-manager.enable = true;
  programs.password-store = {
    enable = true;
    settings = {};
  };
}
