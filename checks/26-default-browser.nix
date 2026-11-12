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
    lib.assertMsg (lib.any (p: lib.getName p == "librewolf") hm.home.packages)
    "${name}: LibreWolf must be installed"
    && lib.assertMsg ((hm.home.sessionVariables.BROWSER or "") == "librewolf")
    "${name}: LibreWolf must be the default browser for command-line applications"
    && lib.assertMsg (mimeApps.force && lib.elem "[Default Applications]" entries)
    "${name}: default application associations must be managed declaratively"
    && lib.all (mime:
      lib.assertMsg (lib.elem "${mime}=librewolf.desktop" entries)
      "${name}: ${mime} must open in LibreWolf")
    mimeTypes
    && lib.assertMsg (lib.hasInfix "[Added Associations]\napplication/pdf=librewolf.desktop;" mimeApps.text)
    "${name}: LibreWolf must advertise PDF support through an added association";
in
  c.mkHostCheck "26-default-browser" assertHost (lib.attrValues hosts)
