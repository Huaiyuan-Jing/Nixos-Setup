{lib, pkgs, ...}: let
  colors = (lib.importJSON ../home/claude-ember.json).dark;
  margin = horizontal: vertical: {
    Left = horizontal;
    Right = horizontal;
    Top = vertical;
    Bottom = vertical;
  };
  panel = name: {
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
  theme = lib.generators.toINI {} (lib.recursiveUpdate (panel "InputPanel" // panel "Menu") {
    Metadata = {
      Name = "Claude Ember";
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
  assets = pkgs.runCommand "fcitx5-claude-ember" {} ''
    dir=$out/share/fcitx5/themes/claude-ember
    mkdir -p "$dir"
    cp ${pkgs.fcitx5}/share/fcitx5/themes/default-dark/*.svg "$dir/"
    cp ${pkgs.writeText "theme.conf" theme} "$dir/theme.conf"

    # Keep literary and historical entries out of everyday suggestions.
    dir=$out/share/fcitx5/pinyin/dictionaries
    mkdir -p "$dir"
    ln -s ${pkgs.fcitx5-pinyin-zhwiki}/share/fcitx5/pinyin/dictionaries/{zhwiki,web-slang}.dict "$dir/"
  '';
in {
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5 = {
      addons = [pkgs.qt6Packages.fcitx5-chinese-addons pkgs.fcitx5-gtk assets];
      settings.addons = {
        classicui.globalSection = {
          Theme = "claude-ember";
          DarkTheme = "claude-ember";
          UseAccentColor = false;
        };
        # Cloud lookup remains opt-in per user.
        pinyin.globalSection.CloudPinyinIndex = 1;
      };
    };
  };
}
