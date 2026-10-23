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
    p7zip
    unrar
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
