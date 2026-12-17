{
  config,
  lib,
  pkgs,
  ...
}: let
  palette = lib.importJSON ./claude-ember.json;
  ansi = colors: map (name: colors.${name}) ["black" "red" "green" "yellow" "blue" "magenta" "cyan" "white"];
  terminalTheme = terminal: {
    inherit (terminal) background foreground;
    cursor-color = terminal.cursor;
    cursor-text = terminal.cursor_text;
    selection-background = terminal.selection_bg;
    selection-foreground = terminal.selection_fg;
    # Starship and Fastfetch use these ANSI slots in both modes.
    palette = lib.imap0 (i: color: "${toString i}=${color}") (ansi terminal.normal ++ ansi terminal.bright);
  };
  ember = pkgs.callPackage ./ember-theme.nix {inherit palette;};
  lock = "${pkgs.noctalia}/bin/noctalia msg session lock";
  display = status: "${pkgs.niri}/bin/niri msg action power-${status}-monitors";
  lockScreen = display "off" + "; " + lock;
in {
  imports = [./helium.nix];

  # Thunar reads the user's existing GTK bookmarks, including GVfs locations.
  xfconf.settings.thunar = {
    last-side-pane = "THUNAR_SIDEPANE_TYPE_SHORTCUTS";
    last-view = "ThunarDetailsView";
    last-location-bar = "ThunarLocationButtons";
    last-menubar-visible = false;
    last-show-hidden = false;
    last-separator-position = 241;
    last-details-view-visible-columns = "THUNAR_COLUMN_NAME,THUNAR_COLUMN_SIZE,THUNAR_COLUMN_DATE_MODIFIED";
    last-details-view-zoom-level = "THUNAR_ZOOM_LEVEL_38_PERCENT";
    last-compact-view-zoom-level = "THUNAR_ZOOM_LEVEL_38_PERCENT";
    shortcuts-icon-size = "THUNAR_ICON_SIZE_16";
    tree-icon-size = "THUNAR_ICON_SIZE_16";
    misc-tree-lines-in-tree-sidepane = true;
    misc-small-toolbar-icons = true;
    misc-date-style = "THUNAR_DATE_STYLE_CUSTOM";
    misc-date-custom-style = "%Y-%m-%d   %H:%M";
    misc-folder-item-count = "THUNAR_FOLDER_ITEM_COUNT_ONLY_LOCAL";
    misc-compact-view-max-chars = 24;
  };

  home.packages = [
    ember
    pkgs.fastfetch
    pkgs.librewolf
    (import ./calibre.nix pkgs)
  ];
  xdg.configFile."fastfetch/config.jsonc".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/Nixos-Setup/modules/fastfetch/config.jsonc";
  programs.ghostty = {
    enable = true;
    themes = {
      Ember-Light = terminalTheme palette.light.terminal;
      Ember-Dark = terminalTheme palette.dark.terminal // {background-opacity = 0.93;};
    };
    settings = {
      working-directory = "home";
      window-inherit-working-directory = false;
      copy-on-select = "clipboard";
      font-family = "JetBrainsMono Nerd Font";
      # JetBrains Mono's native ~1.3em cells become ~1.68em.
      adjust-cell-height = "30%";
      theme = "light:Ember-Light,dark:Ember-Dark";
      background-opacity-cells = true; # Include painted backgrounds in TUIs.
    };
  };
  services.easyeffects.enable = true;
  xdg.configFile."noctalia/palettes/Claude-Ember.json".source = ./claude-ember.json;
  programs.noctalia = {
    enable = true;
    settings = {
      hooks = {
        started = "noctalia msg caffeine-enable; ${lib.getExe ember} sync";
        theme_mode_changed = "${lib.getExe ember} sync";
      };
      bar.default.background_opacity = 0.9;
      theme = {
        source = "custom";
        custom_palette = "Claude-Ember";
        mode = "auto";
        shell_mode = "follow";
        sync_color_scheme = true;
      };
    };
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
