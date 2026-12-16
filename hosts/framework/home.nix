{
  imports = [./speakers.nix];
  # Required for fprintd enrollment under Niri.
  programs.noctalia.settings.shell.polkit_agent = true;
}
