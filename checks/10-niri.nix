{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    source = hm.xdg.configFile."niri".source or null;
    declared = hm.niriRepoPath;
    declaredStr = toString declared;
    outOfStore = lib.hasPrefix "/" declaredStr && !lib.hasPrefix "/nix/store" declaredStr;
    wrapperName = "hm_" + builtins.baseNameOf declaredStr;
    sourceName = lib.last (lib.splitString "-" (builtins.baseNameOf (toString source)));
  in
    lib.assertMsg (builtins.hasAttr "niri" hm.xdg.configFile) "${name}: niri config not managed"
    && lib.assertMsg outOfStore "${name}: niri repo path must live outside the store"
    && lib.assertMsg (source != null && sourceName == wrapperName)
    "${name}: niri source is not the out-of-store wrapper for the declared path (eval seam is weak by design: untracked files like layout.kdl are not observable)";
in
  c.mkHostCheck "10-niri" assertHost [thinkpad desktop]
