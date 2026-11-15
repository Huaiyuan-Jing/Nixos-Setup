{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.librewolfUi;

  # `Ctrl+`/`Ctrl-` only zoom web content; the browser chrome (tab strip, the
  # vertical-tabs sidebar, bookmarks and toolbars) is sized by these preferences.
  # `pref()` instead of `defaultPref()` because it is enforced on every start, so
  # a stale `user_pref` in the runtime profile's prefs.js cannot win. The path is
  # LibreWolf's XDG overrides location; see modules/librewolf/README.md and
  # checks/40-librewolf-ui-scale.nix.
  overrides = ''
    // managed by NixOS-Setup: edit modules/librewolf/librewolf.nix, not this file
    pref("layout.css.devPixelsPerPx", "${cfg.devPixelsPerPx}");
    pref("ui.textScaleFactor", ${toString cfg.textScaleFactor});
    pref("browser.display.os-zoom-behavior", ${toString cfg.osZoomBehavior});
    pref("browser.uidensity", ${toString cfg.uidensity});
  '';
in {
  options.librewolfUi = {
    devPixelsPerPx = lib.mkOption {
      type = lib.types.str;
      default = "-1.0";
      description = ''
        CSS pixels per device pixel for LibreWolf. The default follows the
        compositor's output scale (niri's `scale`), which keeps the browser
        crisp and sized like other applications. A positive value such as "1.35"
        overrides the compositor scale for the whole window.
      '';
    };
    textScaleFactor = lib.mkOption {
      type = lib.types.ints.between 100 200;
      default = 110;
      description = ''
        Firefox's system text-scale factor, as a percentage (100 = upstream).
        Linux Firefox has a single window device pixel ratio, so with
        `osZoomBehavior = 1` this is proportional zoom: chrome and page content
        both grow. Window Device Pixel Ratio in about:support therefore reads
        compositor scale x textScaleFactor / 100 (desktop: 1.25 x 1.1 = 1.375),
        not the compositor scale alone.
      '';
    };
    osZoomBehavior = lib.mkOption {
      type = lib.types.enum [0 1 2];
      default = 1;
      description = ''
        How the OS-level scale reaches the browser: 0 ignore it, 1 proportional
        zoom (upstream default, chrome and content), 2 text-only zoom (content
        images keep their size). Declared explicitly so an upstream default
        change cannot silently alter the UI model.
      '';
    };
    uidensity = lib.mkOption {
      type = lib.types.enum [0 1 2];
      default = 0;
      description = "Toolbar density: 0 normal, 1 compact, 2 touch.";
    };
    mimeTypes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "x-scheme-handler/http"
        "x-scheme-handler/https"
        "text/html"
        "application/xhtml+xml"
        "application/pdf"
      ];
      description = ''
        MIME types that resolve to LibreWolf in mimeapps.list. Consumed by
        modules/home/common.nix, which owns the single mimeapps.list writer.
      '';
    };
  };

  config = {
    home.packages = [pkgs.librewolf];

    home.sessionVariables.BROWSER = "librewolf";

    xdg.configFile."librewolf/librewolf/librewolf.overrides.cfg" = {
      force = true;
      text = overrides;
    };
  };
}
