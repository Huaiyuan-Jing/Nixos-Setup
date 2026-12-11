{...}: {
  imports = [
    ../../modules/home/common.nix
    ../../modules/easyeffects/framework-13-pro.nix
  ];

  # Noctalia's built-in polkit agent, so polkit prompts (e.g. fprintd
  # enroll/list) can be authorized in the niri session.
  programs.noctalia.settings.shell.polkit_agent = true;
}
