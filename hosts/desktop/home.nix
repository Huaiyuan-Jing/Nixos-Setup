{
  imports = [./speakers.nix];
  niriLayoutSeed = ./niri-layout.kdl;

  # GNOME is the fallback session and handles its own idle/lock behavior.
  xdg.configFile."systemd/user/swayidle.service.d/session.conf".text = ''
    [Unit]
    ConditionEnvironment=XDG_CURRENT_DESKTOP=niri
  '';
}
