{
  lib,
  pkgs,
  thinkpad,
  desktop,
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  expectedFolders = {
    "Documents" = {
      id = "default";
      path = "/home/hyjing/Documents";
    };
    "Code" = {
      id = "ajz7t-ucwpu";
      path = "/home/hyjing/Code";
    };
    "Config" = {
      id = "skyop-3ukkc";
      path = "/home/hyjing/Config";
    };
    "CalibreLib" = {
      id = "wkcpg-nj4tv";
      path = "/home/hyjing/CalibreLib";
    };
  };
  shape = folders: builtins.mapAttrs (_: v: {
    id = v.id;
    path = v.path;
    ignorePerms = v.ignorePerms;
  }) folders;
  assertHost = host: name: let
    st = host.config.services.syncthing;
    peer = host.config.syncthingPairing.peer;
    folders = st.settings.folders;
    devices = st.settings.devices;
    foldersOk = shape folders == expectedFolders;
    ignorePermsOk = builtins.all (f: f.ignorePerms == true) (builtins.attrValues folders);
    peerOnlyOk = builtins.all (f: f.devices == [peer.name]) (builtins.attrValues folders);
    devicesOk = builtins.attrNames devices == [peer.name] && devices.${peer.name}.id == peer.id;
  in
    lib.assertMsg st.enable "${name}: syncthing not enabled"
    && lib.assertMsg foldersOk "${name}: folder set diverged from the declared pairing"
    && lib.assertMsg ignorePermsOk "${name}: a folder lost ignorePerms"
    && lib.assertMsg peerOnlyOk "${name}: a folder must send only to the declared peer"
    && lib.assertMsg devicesOk "${name}: device set must be exactly the declared peer"
    && lib.assertMsg (st.settings.gui.address == "127.0.0.1:8384") "${name}: GUI not loopback-bound"
    && lib.assertMsg (st.user == "hyjing" && st.group == "users" && st.dataDir == "/home/hyjing") "${name}: syncthing user/group/dataDir mismatch";
  sameAcrossHosts = shape thinkpad.config.services.syncthing.settings.folders == shape desktop.config.services.syncthing.settings.folders;
  ok = lib.assertMsg (assertHost thinkpad "thinkpad") "thinkpad pairing check failed"
    && lib.assertMsg (assertHost desktop "desktop") "desktop pairing check failed"
    && lib.assertMsg sameAcrossHosts "folder maps differ between hosts";
in
  c.runCheck "11-syncthing-pairing" ok
