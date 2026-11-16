# modules/syncthing/pairing.nix
{
  config,
  lib,
  pkgs,
  ...
}: let
  mesh = import ../mesh/mesh.nix;
  ignores = import ./ignores.nix;
  folderPaths = {
    Documents = "/home/hyjing/Documents";
    CalibreLib = "/home/hyjing/CalibreLib";
    Code = "/home/hyjing/Code";
  };
  hostName = config.networking.hostName;
  ids = mesh.syncthingDeviceIds;
  hostPeers = builtins.filter (n: n != hostName) (builtins.attrNames mesh.hosts);
  deviceNames = hostPeers ++ builtins.attrNames mesh.externalDevices;
  # Code is deliberately limited to the NAS; a new external device does not opt
  # in automatically. Renaming the NAS must update this list and mesh.json.
  codeExternalPeers = ["truenas"];
  codeDevices = hostPeers ++ codeExternalPeers;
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
    if [ ! -d ${folderPaths.${folder}} ]; then
      ${pkgs.coreutils}/bin/install -d -m0755 -o hyjing -g users ${folderPaths.${folder}}
    fi
    ${pkgs.coreutils}/bin/install -m0644 -o hyjing -g users \
      ${seedFile folder} ${folderPaths.${folder}}/.stignore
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
          path = folderPaths.Documents;
          devices = deviceNames;
          ignorePerms = true;
          ignorePatterns = ignores.Documents;
        };
        "Code" = {
          id = "ajz7t-ucwpu";
          path = folderPaths.Code;
          devices = codeDevices;
          ignorePerms = true;
          ignorePatterns = ignores.Code;
        };
        "CalibreLib" = {
          id = "wkcpg-nj4tv";
          path = folderPaths.CalibreLib;
          devices = deviceNames;
          ignorePerms = true;
          ignorePatterns = ignores.CalibreLib;
        };
      };
    };
  };
}
