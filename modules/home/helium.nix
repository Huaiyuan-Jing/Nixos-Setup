{
  inputs,
  lib,
  pkgs,
  ...
}: let
  helium = inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default;
  palette = lib.importJSON ./claude-ember.json;
  rgb = hex: map (offset: lib.fromHexString (builtins.substring offset 2 hex)) [1 3 5];
  theme = mode: let
    colors = palette.${mode};
  in {
    name = "helium/themes/claude-ember-${mode}/manifest.json";
    value.text = builtins.toJSON {
      manifest_version = 3;
      name = "Claude Ember ${mode}";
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
  };
  apply = pkgs.writeShellScriptBin "helium-claude-ember" ''
    exec ${pkgs.python3}/bin/python3 ${./helium-theme.py} \
      ${helium}/bin/helium ${pkgs.glib}/bin/gsettings \
      ${lib.escapeShellArg palette.light.secondary} ${lib.escapeShellArg palette.dark.secondary} "$@"
  '';
  launcher = pkgs.writeShellScriptBin "helium" ''
    # Theme setup must never prevent opening a link or starting the browser.
    ${apply}/bin/helium-claude-ember --auto "$@" || echo "Helium: could not update Claude Ember" >&2
    exec ${helium}/bin/helium "$@"
  '';
in {
  # The browser writes Cached Theme.pak beside each manifest.
  xdg.dataFile = builtins.listToAttrs (map theme ["light" "dark"]);
  home.sessionVariables.BROWSER = "helium";
  home.packages = [
    apply
    (pkgs.symlinkJoin {
      name = "helium-claude-ember-${helium.version}";
      paths = [launcher helium];
      meta.mainProgram = "helium";
    })
  ];
}
