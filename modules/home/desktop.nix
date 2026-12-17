{config, inputs, pkgs, ...}: let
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
  xdg.configFile."fastfetch/config.jsonc".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Nixos-Setup/modules/fastfetch/config.jsonc";
  programs.ghostty = {
    enable = true;
    settings = {
      working-directory = "home";
      window-inherit-working-directory = false;
      copy-on-select = "clipboard";
      font-family = "JetBrainsMono Nerd Font";
      theme = "Claude Dark";
      foreground = "#c5bfb4";
      # Starship uses cyan for directories and magenta for branches.
      palette = [
        "0=#484640"
        "1=#c97065"
        "2=#94a58b"
        "3=#c7ad69"
        "4=#8da5b8"
        "5=#c5a477"
        "6=#d97757"
        "7=#c5bfb4"
        "8=#888681"
        "9=#df897d"
        "10=#acbd9e"
        "11=#ddc486"
        "12=#a6bdce"
        "13=#dbbc92"
        "14=#e79374"
        "15=#d8d2c7"
      ];
      background-opacity = 0.93;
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
