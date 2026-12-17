{pkgs, ...}: {
  imports = [./speakers.nix ../../modules/librewolf/librewolf.nix];
  home.packages = [pkgs.librewolf pkgs.tor-browser];
  # Required for fprintd enrollment under Niri.
  programs.noctalia.settings.shell.polkit_agent = true;
}
