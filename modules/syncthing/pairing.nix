# modules/syncthing/pairing.nix
{
  config,
  lib,
  ...
}: let
  cfg = config.syncthingPairing;
  peer = cfg.peer;
in {
  options.syncthingPairing.peer = lib.mkOption {
    type = lib.types.submodule {
      options = {
        name = lib.mkOption {
          type = lib.types.str;
          description = "Name of the peer device in the Syncthing pairing.";
        };
        id = lib.mkOption {
          type = lib.types.str;
          description = "Device id of the peer in the Syncthing pairing.";
        };
      };
    };
    description = "The single peer this host's Syncthing pairs with.";
  };
  config = {
    services.syncthing = {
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
        devices.${peer.name} = {id = peer.id;};
        folders = {
          "Documents" = {
            id = "default";
            path = "/home/hyjing/Documents";
            devices = [peer.name];
            ignorePerms = true;
          };
          "Code" = {
            id = "ajz7t-ucwpu";
            path = "/home/hyjing/Code";
            devices = [peer.name];
            ignorePerms = true;
          };
          "Config" = {
            id = "skyop-3ukkc";
            path = "/home/hyjing/Config";
            devices = [peer.name];
            ignorePerms = true;
          };
          "CalibreLib" = {
            id = "wkcpg-nj4tv";
            path = "/home/hyjing/CalibreLib";
            devices = [peer.name];
            ignorePerms = true;
          };
        };
      };
    };
  };
}
