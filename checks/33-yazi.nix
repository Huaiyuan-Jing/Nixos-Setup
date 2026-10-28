{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  media = "sftp://truenas//mnt/Data/jellyfin_media_lib";
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    yazi = hm.programs.yazi;
    keys = yazi.keymap.mgr.prepend_keymap or [];
  in
    lib.assertMsg (yazi.enable
      && lib.versionAtLeast yazi.package.version "26.9.1"
      && lib.any (p: p.drvPath == yazi.finalPackage.drvPath) hm.home.packages)
    "${name}: shared Yazi with current native SFTP must be installed"
    && lib.assertMsg (!yazi.enableZshIntegration
      && yazi.shellWrapperName == "y"
      && lib.hasInfix "function y()" hm.programs.zsh.initContent
      && lib.hasInfix "[ -d \"$cwd\" ] && builtin cd" hm.programs.zsh.initContent)
    "${name}: Zsh must load the official y() wrapper, not Home Manager's older wrapper"
    && lib.assertMsg (yazi.vfs == {
      sftp.truenas = {
        host = "truenas-scale.tailf23c91.ts.net";
        user = "truenas_admin";
        port = 22;
      };
    })
    "${name}: TrueNAS VFS must use the current sftp schema with no embedded credentials"
    && lib.assertMsg (lib.any (k: k.on == ["g" "s"] && k.run == "cd ${media}") keys
      && lib.any (k: k.on == ["t" "s"] && k.run == "tab_create ${media}") keys)
    "${name}: TrueNAS media must be reachable in the current tab and a new tab"
    && lib.assertMsg ((yazi.plugins.piper.package.drvPath or "") == host.pkgs.yaziPlugins.piper.drvPath
      && builtins.length (yazi.settings.plugin.prepend_previewers or []) >= 10
      && !(yazi.settings.plugin ? previewers)
      && !(yazi.settings.plugin ? preloaders))
    "${name}: locked official Piper must extend, not replace, the native previewers"
    && lib.assertMsg (lib.take 2 yazi.settings.plugin.prepend_previewers == [
      {mime = "vfs/*"; run = "vfs";}
      {mime = "null/*"; run = "null";}
    ])
    "${name}: remote download/error placeholders must take precedence over extension-based readers"
    && lib.assertMsg (
      (yazi.plugins.starship.package.drvPath or "") == host.pkgs.yaziPlugins.starship.drvPath
      && yazi.plugins.starship.setup
      && lib.hasInfix ''require("starship"):setup()'' (hm.xdg.configFile."yazi/init.lua".text or "")
      && lib.any (p: (p.pname or p.name or "") == "starship") yazi.extraPackages
    )
    "${name}: Starship header plugin must be linked, set up in init.lua and on Yazi's PATH"
    && lib.assertMsg (
      (yazi.plugins."smart-filter".package.drvPath or "") == host.pkgs.yaziPlugins.smart-filter.drvPath
      && (yazi.plugins."smart-paste".package.drvPath or "") == host.pkgs.yaziPlugins.smart-paste.drvPath
      && (yazi.plugins.system-clipboard.package.drvPath or "") == host.pkgs.yaziPlugins.clipboard.drvPath
      # Yazi 26.9.1+ reserves the built-in plugin name `clipboard`; a custom
      # plugin with that name triggers a deprecation popup on every yank.
      && !(yazi.plugins ? clipboard)
    )
    "${name}: smart-filter, smart-paste and system-clipboard must use the pinned nixpkgs plugins"
    && lib.assertMsg (
      lib.any (k: k.on == "F" && k.run == "plugin smart-filter") keys
      && !lib.any (k: k.on == "f") keys
      && lib.any (k: k.on == "p" && k.run == "plugin smart-paste") keys
      && lib.any (k: k.on == "y" && k.run == ["yank" "plugin system-clipboard -- --action=copy"]) keys
      && lib.any (k: k.on == "x" && k.run == ["yank --cut" "plugin system-clipboard -- --action=copy"]) keys
      && lib.any (k: k.on == "<C-p>" && k.run == "plugin system-clipboard -- --action=paste") keys
    )
    "${name}: smart filter/paste and system clipboard must be bound to F, p, y, x and Ctrl-p, leaving native f untouched"
    && lib.assertMsg (lib.any (p: (p.pname or p.name or "") == "wl-clipboard") yazi.extraPackages)
    "${name}: system clipboard integration requires wl-clipboard on Yazi's PATH";
in
  (c.mkHostCheck "33-yazi" assertHost (lib.attrValues hosts)).overrideAttrs (_: {
    nativeBuildInputs = [pkgs.zsh (pkgs.python3.withPackages (p: [p.pyarrow p.openpyxl]))];
    buildCommand = ''
      export HOME="$TMPDIR/home"
      export XDG_CONFIG_HOME="$HOME/.config"
      export XDG_CACHE_HOME="$HOME/.cache"
      mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
      zsh -f ${./yazi-wrapper.zsh} ${../modules/zsh/zshrc.zsh}
      ${lib.concatMapStringsSep "\n" (host: let
        hm = host.config.home-manager.users.hyjing;
        yazi = hm.programs.yazi;
      in ''
        echo "Validating Yazi for ${host.config.networking.hostName}"
        ${lib.getExe yazi.finalPackage} --version
        python3 - ${hm.xdg.configFile."yazi/vfs.toml".source} ${hm.xdg.configFile."yazi/keymap.toml".source} ${hm.xdg.configFile."yazi/yazi.toml".source} <<'PY'
      import sys, tomllib
      for path in sys.argv[1:]:
          with open(path, "rb") as f:
              tomllib.load(f)
      PY
        mkdir -p ${host.config.networking.hostName}/config/plugins
        cd ${host.config.networking.hostName}
        ln -s ${hm.xdg.configFile."yazi/yazi.toml".source} config/yazi.toml
        ln -s ${hm.xdg.configFile."yazi/keymap.toml".source} config/keymap.toml
        ln -s ${hm.xdg.configFile."yazi/vfs.toml".source} config/vfs.toml
        ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: value: "ln -s ${value.package} config/plugins/${name}.yazi") yazi.plugins)}
        ln -s ${hm.xdg.configFile."yazi/init.lua".source} config/init.lua
        (
          export PATH=${lib.makeBinPath (yazi.extraPackages ++ (with host.pkgs; [file _7zz-rar ffmpeg-headless resvg poppler-utils]))}:"$PATH"
          python3 ${./yazi-preview.py} config/yazi.toml ${lib.getExe yazi.finalPackage} "$PWD/config"
        )
        cd ..
      '') (lib.attrValues hosts)}
      touch "$out"
    '';
  })
