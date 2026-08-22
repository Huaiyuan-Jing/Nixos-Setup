# modules/syncthing/pairing.nix
{
  config,
  lib,
  ...
}: let
  mesh = import ../mesh/mesh.nix;
  hostName = config.networking.hostName;
  peers = builtins.filter (n: n != hostName) (builtins.attrNames mesh.hosts);
  devices = builtins.listToAttrs (map (name: {
      name = name;
      value = {
        id = mesh.hosts.${name}.syncthingId;
      };
    })
    peers);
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
          devices = peers;
          ignorePerms = true;
        };
        "Code" = {
          id = "ajz7t-ucwpu";
          path = "/home/hyjing/Code";
          devices = peers;
          ignorePerms = true;
        };
        "Config" = {
          id = "skyop-3ukkc";
          path = "/home/hyjing/Config";
          devices = peers;
          ignorePerms = true;
        };
        "CalibreLib" = {
          id = "wkcpg-nj4tv";
          path = "/home/hyjing/CalibreLib";
          devices = peers;
          ignorePerms = true;
        };
      };
    };
  };
}
