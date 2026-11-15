{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  overridesPath = "librewolf/librewolf/librewolf.overrides.cfg";

  # `layout.css.devPixelsPerPx` is a string pref: "-1.0" follows the compositor,
  # a positive value replaces it for the whole browser. Anything else is drift.
  # The regex guards `fromJSON`, whose parse failures `tryEval` does not catch.
  dppxOk = value: let
    numeric = builtins.match "[0-9]+(\\.[0-9]+)?" value != null;
    dppx = builtins.fromJSON value;
  in
    value == "-1.0" || (numeric && dppx >= 1.0 && dppx <= 2.0);

  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    ui = hm.librewolfUi;
    file = hm.xdg.configFile.${overridesPath};
    expected = [
      ''pref("layout.css.devPixelsPerPx", "${ui.devPixelsPerPx}");''
      ''pref("ui.textScaleFactor", ${toString ui.textScaleFactor});''
      ''pref("browser.display.os-zoom-behavior", ${toString ui.osZoomBehavior});''
      ''pref("browser.uidensity", ${toString ui.uidensity});''
    ];
  in
    lib.assertMsg (hm.xdg.configFile ? "librewolf/librewolf/librewolf.overrides.cfg")
    "${name}: LibreWolf UI scale must be declared in ${overridesPath}"
    && lib.assertMsg ((file.force or false) == true)
    "${name}: LibreWolf's overrides file must be managed declaratively (force = true)"
    && lib.assertMsg (lib.all (line: lib.hasInfix line file.text) expected)
    "${name}: LibreWolf's overrides file must pin the librewolfUi values"
    && lib.assertMsg (!lib.hasInfix "defaultPref(" file.text)
    "${name}: UI scale prefs must use pref(), not defaultPref(), so profile prefs cannot win"
    && lib.assertMsg (dppxOk ui.devPixelsPerPx)
    "${name}: librewolfUi.devPixelsPerPx must be \"-1.0\" or a positive value between 1.0 and 2.0"
    && lib.assertMsg (ui.textScaleFactor >= 100 && ui.textScaleFactor <= 200)
    "${name}: librewolfUi.textScaleFactor must stay within 100-200 percent";
in
  c.mkHostCheck "40-librewolf-ui-scale" assertHost (lib.attrValues hosts)
