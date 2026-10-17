{
  inputs,
  pkgs,
  ...
}: {
  imports = [
    ../gpg/gpg.nix
    ../niri/niri.nix
    ../fish/fish.nix
    ../fastfetch/fastfetch.nix
    ../kitty/kitty.nix
    ../helix/helix.nix
    ../nixvim/nixvim.nix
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
    calibre
    obsidian
    prismlauncher
    lutris
    libreoffice
    # opencode2 is the only OpenCode CLI; `opencode`/`oc` are fish wrappers
    # (modules/fish/fish/config.fish). See modules/opencode/opencode.nix.
    # Node.js for the archify opencode skill CLI (modules/opencode/opencode.nix)
    nodejs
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
    x-scheme-handler/http=librewolf.desktop
    x-scheme-handler/https=librewolf.desktop
    text/html=librewolf.desktop
    application/xhtml+xml=librewolf.desktop
    application/pdf=librewolf.desktop

    [Added Associations]
    application/pdf=librewolf.desktop;
  '';
  xdg.configFile."mimeapps.list".force = true;

  programs.noctalia.enable = true;
  programs.home-manager.enable = true;
  programs.password-store = {
    enable = true;
    settings = {};
  };
}
