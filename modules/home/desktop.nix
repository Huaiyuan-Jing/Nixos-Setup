{inputs, pkgs, ...}: let
  lock = "${pkgs.noctalia}/bin/noctalia msg session lock";
  display = status: "${pkgs.niri}/bin/niri msg action power-${status}-monitors";
  lockScreen = display "off" + "; " + lock;
in {
  home.packages = [
    pkgs.fastfetch
    pkgs.librewolf
    inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default
    (import ./calibre.nix pkgs)
  ];
  home.sessionVariables.BROWSER = "helium";
  xdg.configFile."fastfetch/config.jsonc".source = ../fastfetch/config.jsonc;
  programs.ghostty = {
    enable = true;
    settings = {
      working-directory = "home";
      window-inherit-working-directory = false;
      copy-on-select = "clipboard";
      font-family = "JetBrainsMono Nerd Font";
      theme = "Ayu Mirage";
      background-opacity = 0.95;
      background-opacity-cells = true; # Include painted backgrounds in TUIs.
    };
  };
  services.easyeffects.enable = true;
  programs.noctalia = {
    enable = true;
    settings.hooks.started = "noctalia msg caffeine-enable";
  };

  services.swayidle = {
    enable = true;
    timeouts = [
      {
        timeout = 1800;
        command = "${pkgs.libnotify}/bin/notify-send 'Locking in 5 seconds' -t 5000";
      }
      {
        timeout = 1805;
        command = lock;
      }
      {
        timeout = 2400;
        command = display "off";
        resumeCommand = display "on";
      }
      {
        timeout = 3600;
        command = "${pkgs.systemd}/bin/systemctl suspend";
      }
    ];
    events = {
      "before-sleep" = lockScreen;
      "after-resume" = display "on";
      "lock" = lockScreen;
      "unlock" = display "on";
    };
  };
}
