# modules/syncthing/pairing.nix
{
  config,
  lib,
  ...
}: let
  mesh = import ../mesh/mesh.nix;
  hostName = config.networking.hostName;
  ids = mesh.syncthingDeviceIds;
  hostPeers = builtins.filter (n: n != hostName) (builtins.attrNames mesh.hosts);
  deviceNames = hostPeers ++ builtins.attrNames mesh.externalDevices;
  devices = builtins.listToAttrs (map (name: {
      inherit name;
      value = {
        id = ids.${name};
      };
    })
    deviceNames);
in {
  config.services.syncthing = {
    enable = true;
    user = "hyjing";
    group = "users";
    dataDir = "/home/hyjing";
    openDefaultPorts = true;
    settings = {
      gui = {
        user = "hyjing";
        address = "127.0.0.1:8384";
      };
      devices = devices;
      folders = {
        "Documents" = {
          id = "default";
          path = "/home/hyjing/Documents";
          devices = deviceNames;
          ignorePerms = true;
        };
        "Code" = {
          id = "ajz7t-ucwpu";
          path = "/home/hyjing/Code";
          devices = deviceNames;
          ignorePerms = true;
        };
        "CalibreLib" = {
          id = "wkcpg-nj4tv";
          path = "/home/hyjing/CalibreLib";
          devices = deviceNames;
          ignorePerms = true;
        };
      };
    };
  };
}
