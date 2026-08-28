{
  lib,
  pkgs,
  hosts,
  mesh,
  ...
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
  }) folders;
  hostList = lib.attrValues hosts;
  assertHost = host: name: let
    st = host.config.services.syncthing;
    peerNames = builtins.filter (n: n != name) (builtins.attrNames mesh.hosts);
    folders = st.settings.folders;
    devices = st.settings.devices;
    foldersOk = shape folders == expectedFolders;
    ignorePermsOk = builtins.all (f: f.ignorePerms == true) (builtins.attrValues folders);
    devicesOk = builtins.attrNames devices == peerNames
      && builtins.all (n: devices.${n}.id == mesh.hosts.${n}.syncthingId) peerNames;
    foldersSendOk = builtins.all (f: f.devices == peerNames) (builtins.attrValues folders);
  in
    lib.assertMsg st.enable "${name}: syncthing not enabled"
    && lib.assertMsg foldersOk "${name}: folder set diverged from the declared pairing"
    && lib.assertMsg ignorePermsOk "${name}: a folder lost ignorePerms"
    && lib.assertMsg devicesOk "${name}: device set must be exactly the mesh peers with declared ids"
    && lib.assertMsg foldersSendOk "${name}: a folder must send to every mesh peer"
    && lib.assertMsg (st.settings.gui.address == "127.0.0.1:8384") "${name}: GUI not loopback-bound"
    && lib.assertMsg (st.user == "hyjing" && st.group == "users" && st.dataDir == "/home/hyjing") "${name}: syncthing user/group/dataDir mismatch";
  reference = (lib.head hostList).config.services.syncthing.settings.folders;
  sameAcrossHosts = builtins.all (h: shape h.config.services.syncthing.settings.folders == shape reference) hostList;
  ok = builtins.foldl'
    (acc: host: acc && lib.assertMsg (assertHost host host.config.networking.hostName) "${host.config.networking.hostName} 11-syncthing-pairing check failed")
    (lib.assertMsg sameAcrossHosts "folder maps differ between hosts")
    hostList;
in
  c.runCheck "11-syncthing-pairing" ok
