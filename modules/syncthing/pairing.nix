# modules/syncthing/pairing.nix
{
  config,
  lib,
  pkgs,
  ...
}: let
  mesh = import ../mesh/mesh.nix;
  ignores = import ./ignores.nix;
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
  seedFile = folder:
    pkgs.writeText "stignore-${folder}"
    (builtins.concatStringsSep "\n" ignores.${folder} + "\n");
  seedScript = lib.concatStringsSep "\n" (lib.mapAttrsToList (folder: _: ''
    ${pkgs.coreutils}/bin/install -d -m0755 -o hyjing -g users /home/hyjing/${folder}
    ${pkgs.coreutils}/bin/install -m0644 -o hyjing -g users \
      ${seedFile folder} /home/hyjing/${folder}/.stignore
  '') ignores);
in {
  # Seed every .stignore before Syncthing starts: syncthing-init adds a folder
  # through the REST API before it posts ignorePatterns, and that first scan
  # must already exclude build output.
  config.system.activationScripts."syncthing-ignores" = lib.stringAfter ["users"] seedScript;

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
          ignorePatterns = ignores.Documents;
        };
        "Code" = {
          id = "ajz7t-ucwpu";
          path = "/home/hyjing/Code";
          devices = hostPeers ++ ["truenas"];
          ignorePerms = true;
          ignorePatterns = ignores.Code;
        };
        "CalibreLib" = {
          id = "wkcpg-nj4tv";
          path = "/home/hyjing/CalibreLib";
          devices = deviceNames;
          ignorePerms = true;
          ignorePatterns = ignores.CalibreLib;
        };
      };
    };
  };
}
