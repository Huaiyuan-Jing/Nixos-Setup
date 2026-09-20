{
  inputs,
  pkgs,
  ...
}: let
  officialNoctalia = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
in {
  imports = [
    ../gpg/gpg.nix
    ../niri/niri.nix
    ../fish/fish.nix
    ../fastfetch/fastfetch.nix
    ../kitty/kitty.nix
    ../helix/helix.nix
    ../swayidle/swayidle.nix
    ../easyeffects/easyeffects.nix
    ../opencode/opencode.nix
  ];
  home.stateVersion = "24.11";

  home.packages = with pkgs; [
    nixd
    alejandra
    wl-clipboard
    btop-rocm
    p7zip
    inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default
    signal-desktop
    sshfs
    tree
    zellij
    tor-browser
    calibre
    obsidian
    piliplus
    inputs.llmit.packages.${pkgs.stdenv.hostPlatform.system}.default
    prismlauncher
    libreoffice
    inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.default
    # Node.js for the archify opencode skill CLI (modules/opencode/opencode.nix)
    nodejs
    ollama
    rtk
    inputs.bypy-nix.packages.${pkgs.stdenv.hostPlatform.system}.default
    aria2
    jujutsu
    librewolf
    inputs.superfile.packages.${pkgs.stdenv.hostPlatform.system}.default
    thunderbird-bin
    btrfs-assistant
  ];

  xdg.configFile."mimeapps.list".text = ''
    [Default Applications]
    x-scheme-handler/http=helium.desktop
    x-scheme-handler/https=helium.desktop
    text/html=helium.desktop
  '';
  xdg.configFile."mimeapps.list".force = true;

  programs.noctalia = {
    enable = true;
    package = officialNoctalia;
  };
  programs.home-manager.enable = true;
  programs.password-store = {
    enable = true;
    settings = {};
  };
}
