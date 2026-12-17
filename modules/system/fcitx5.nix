{lib, pkgs, ...}: let
  palette = lib.importJSON ../home/claude-ember.json;
  margin = horizontal: vertical: {
    Left = horizontal;
    Right = horizontal;
    Top = vertical;
    Bottom = vertical;
  };
  panel = colors: name: {
    ${name} = {
      NormalColor = colors.on_surface;
      HighlightCandidateColor = colors.on_primary;
    };
    "${name}/Background" = {
      Color = colors.surface;
      BorderColor = colors.outline_variant;
      BorderWidth = 1;
    };
    "${name}/Background/Margin" = margin 1 1;
    "${name}/ContentMargin" = margin 5 5;
    "${name}/TextMargin" = margin 8 5;
    "${name}/Highlight".Color = colors.primary;
    "${name}/Highlight/Margin" = margin 8 5;
  };
  theme = mode: let
    colors = palette.${mode};
  in lib.generators.toINI {} (lib.recursiveUpdate (panel colors "InputPanel" // panel colors "Menu") {
    Metadata = {
      Name = "Claude Ember ${mode}";
      Version = 1;
      ScaleWithDPI = "True";
    };
    InputPanel = {
      HighlightColor = colors.on_hover;
      HighlightBackgroundColor = colors.hover;
      PageButtonAlignment = "Last Candidate";
    };
    "InputPanel/PrevPage".Image = "prev.svg";
    "InputPanel/NextPage".Image = "next.svg";
    "Menu/CheckBox".Image = "radio.svg";
    "Menu/SubMenu".Image = "arrow.svg";
    "Menu/Separator".Color = colors.outline_variant;
  });
  installTheme = mode: ''
    dir=$out/share/fcitx5/themes/claude-ember-${mode}
    mkdir -p "$dir"
    cp ${pkgs.fcitx5}/share/fcitx5/themes/default${lib.optionalString (mode == "dark") "-dark"}/*.svg "$dir/"
    cp ${pkgs.writeText "theme.conf" (theme mode)} "$dir/theme.conf"
  '';
  assets = pkgs.runCommand "fcitx5-claude-ember" {} ''
    ${installTheme "light"}
    ${installTheme "dark"}

    # Keep literary and historical entries out of everyday suggestions.
    dir=$out/share/fcitx5/pinyin/dictionaries
    mkdir -p "$dir"
    ln -s ${pkgs.fcitx5-pinyin-zhwiki}/share/fcitx5/pinyin/dictionaries/{zhwiki,web-slang}.dict "$dir/"
  '';
in {
  # Keep the redraw fix local to the input-method bundle.
  nixpkgs.overlays = [
    (_: prev: {
      qt6Packages = prev.qt6Packages // {
        fcitx5-with-addons = prev.qt6Packages.fcitx5-with-addons.override {
          fcitx5 = prev.fcitx5.overrideAttrs (old: {
            patches = (old.patches or []) ++ [./fcitx5-redraw-panel.patch];
          });
        };
      };
    })
  ];
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      # GTK's client-side popup reads only Theme, ignoring the portal's
      # DarkTheme selection. Let Niri route text input to ClassicUI instead.
      waylandFrontend = true;
      addons = [pkgs.qt6Packages.fcitx5-chinese-addons pkgs.fcitx5-gtk assets];
      settings.addons = {
        classicui.globalSection = {
          Theme = "claude-ember-light";
          DarkTheme = "claude-ember-dark";
          UseDarkTheme = true;
          UseAccentColor = false;
        };
        # Cloud lookup remains opt-in per user.
        pinyin.globalSection.CloudPinyinIndex = 1;
      };
    };
  };
}
