{pkgs, ...}: let
  # Upstream replaces the LTS asset in place. Verify the model on every update.
  model = pkgs.fetchurl {
    url = "https://github.com/amzxyz/rime-wanxiang-data/releases/download/LTS/wanxiang-lts-zh-hans.gram";
    hash = "sha256-j68GaYigD90x4NgPIx4LjbjqePNBKzIUxwD9PrtTrw4=";
  };
  wanxiang = pkgs.rime-wanxiang.overrideAttrs {
    postInstall = ''
      cd "$out/share/rime-data"
      mv wanxiang_suggested_default.yaml default.yaml
      ln -s ${model} wanxiang-lts-zh-hans.gram

      # Keep the main, mixed-language and reverse lookup encodings in sync.
      for pair in wanxiang:base wanxiang_mixedcode:mixed wanxiang_reverse:reverse; do
        prefix="wanxiang_algebra:/''${pair#*:}"
        substituteInPlace "''${pair%:*}.schema.yaml" \
          --replace-fail "$prefix/全拼" "$prefix/小鹤双拼"
      done
      # Options count from 0, so this selects context reordering.
      predict='  - options: [user_predict_off, user_predict_reorder, user_predict_post]'
      substituteInPlace wanxiang.schema.yaml \
        --replace-fail 'contextual_suggestions: false' 'contextual_suggestions: true' \
        --replace-fail "$predict" "$predict"$'\n    reset: 1'
    '';
  };
in {
  i18n.inputMethod.fcitx5 = {
    addons = [(pkgs.fcitx5-rime.override {rimeDataPkgs = [wanxiang];})];
    # Rime handles both languages. Leave sneak, sprint and jump to games.
    settings.globalOptions.Hotkey = {
      TriggerKeys = "";
      AltTriggerKeys = "";
    };
    settings.inputMethod = {
      "Groups/0" = {
        Name = "Default";
        "Default Layout" = "us";
        DefaultIM = "rime";
      };
      "Groups/0/Items/0".Name = "rime";
      GroupOrder."0" = "Default";
    };
  };

  # Fcitx prefers an existing user profile over /etc/xdg. Migrate only the
  # original US + Shuangpin group, once, without managing future user edits.
  home-manager.users.hyjing = {config, lib, ...}: let
    oldProfile = builtins.toFile "shuangpin-profile" ''
      [Groups/0]
      Name=Default
      Default Layout=us
      DefaultIM=shuangpin
      [Groups/0/Items/0]
      Name=keyboard-us
      [Groups/0/Items/1]
      Name=shuangpin
      [GroupOrder]
      0=Default
    '';
  in {
    xdg.dataFile."fcitx5/rime/default.custom.yaml".source = ./rime-default.custom.yaml;

    home.activation.migrateShuangpin = lib.hm.dag.entryAfter ["linkGeneration"] ''
      profile="${config.xdg.configHome}/fcitx5/profile"
      if [[ -f "$profile" && ! -L "$profile" && ! -e "$profile.before-rime" ]] &&
         ${pkgs.gnused}/bin/sed '/^#/d; /^$/d' "$profile" | ${pkgs.diffutils}/bin/cmp -s - ${oldProfile}; then
        run mv -n "$profile" "$profile.before-rime"
      fi
    '';
  };
}
