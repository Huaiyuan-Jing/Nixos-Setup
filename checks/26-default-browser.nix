{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  mimeTypes = [
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "text/html"
    "application/xhtml+xml"
    "application/pdf"
  ];
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    mimeApps = hm.xdg.configFile."mimeapps.list";
    entries = lib.splitString "\n" mimeApps.text;
  in
    lib.assertMsg (lib.any (p: lib.getName p == "helium") hm.home.packages)
    "${name}: Helium must be installed"
    && lib.assertMsg ((hm.home.sessionVariables.BROWSER or "") == "helium")
    "${name}: Helium must be the default browser for command-line applications"
    && lib.assertMsg (mimeApps.force && lib.elem "[Default Applications]" entries)
    "${name}: default application associations must be managed declaratively"
    && lib.all (mime:
      lib.assertMsg (lib.elem "${mime}=helium.desktop" entries)
      "${name}: ${mime} must open in Helium")
    mimeTypes
    && lib.assertMsg (lib.hasInfix "[Added Associations]\napplication/pdf=helium.desktop;" mimeApps.text)
    "${name}: Helium must advertise PDF support through an added association";
in
  c.mkHostCheck "26-default-browser" assertHost (lib.attrValues hosts)
