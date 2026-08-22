{pkgs, ...}: {
  home.packages = with pkgs; [
    fastfetch
    python3
  ];

  xdg.configFile."fish".source = ./fish;
}
