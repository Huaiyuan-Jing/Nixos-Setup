{pkgs, ...}: {
  home.packages = with pkgs; [
    fastfetch
    python3
  ];

  xdg.configFile."fish".source = ./fish;

  # Fish's config directory is source-managed, so its hook lives in config.fish.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    enableFishIntegration = false;
  };
}
