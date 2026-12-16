{
  # pref() overrides stale prefs.js on restart. Zoom scales both UI and pages.
  xdg.configFile."librewolf/librewolf/librewolf.overrides.cfg" = {
    force = true;
    text = ''
      // managed by NixOS-Setup: edit modules/librewolf/librewolf.nix, not this file
      pref("layout.css.devPixelsPerPx", "-1.0");
      pref("ui.textScaleFactor", 110);
      pref("browser.display.os-zoom-behavior", 1);
      pref("browser.uidensity", 0);
    '';
  };
}
