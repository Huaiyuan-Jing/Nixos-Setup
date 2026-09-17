{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  assertHost = host: name: let
    hm = host.config.home-manager.users.hyjing;
    unit = hm.systemd.user.services.easyeffects or null;
  in
    lib.assertMsg hm.services.easyeffects.enable "${name}: easyeffects is not enabled"
    && lib.assertMsg host.config.programs.dconf.enable
    "${name}: easyeffects requires programs.dconf.enable for its settings backend"
    && lib.assertMsg host.config.services.pipewire.enable
    "${name}: easyeffects requires PipeWire, which the home-manager module does not assert"
    && lib.assertMsg (unit != null && lib.elem "graphical-session.target" (unit.Install.WantedBy or []))
    "${name}: easyeffects user unit is not wired to graphical-session.target";
in
  c.mkHostCheck "18-easyeffects" assertHost (lib.attrValues hosts)
