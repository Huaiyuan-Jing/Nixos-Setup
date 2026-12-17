{
  inputs,
  lib,
  pkgs,
  ...
}: let
  helium = inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default;
  colors = (lib.importJSON ./claude-ember.json).dark;
  rgb = hex: map (offset: lib.fromHexString (builtins.substring offset 2 hex)) [1 3 5];
in {
  # Helium writes Cached Theme.pak beside the manifest, outside the Nix store.
  xdg.dataFile."helium/themes/claude-ember/manifest.json".text = builtins.toJSON {
    manifest_version = 3;
    name = "Claude Ember";
    version = "1.0";
    theme.colors = lib.mapAttrs (_: rgb) {
      frame = colors.surface;
      frame_inactive = colors.surface;
      background_tab = colors.surface;
      tab_background_text = colors.on_surface_variant;
      tab_background_text_inactive = colors.on_surface_variant;
      tab_text = colors.primary;
      toolbar = colors.surface_container;
      toolbar_text = colors.on_surface;
      toolbar_button_icon = colors.secondary;
      bookmark_text = colors.on_surface;
      omnibox_background = colors.surface;
      omnibox_text = colors.on_surface;
      ntp_background = colors.surface;
      ntp_text = colors.on_surface;
      ntp_header = colors.primary;
      ntp_link = colors.tertiary;
    };
  };

  home.sessionVariables.BROWSER = "helium";
  home.packages = [
    helium

    # Native Helium Colors also themes WebUI controls. Apply explicitly with
    # the browser closed: Preferences is user-owned, not a Home Manager file.
    (pkgs.writeShellScriptBin "helium-claude-ember" ''
      exec ${pkgs.python3}/bin/python3 ${./helium-theme.py} \
        ${helium}/bin/helium ${lib.escapeShellArg colors.secondary}
    '')
  ];
}
