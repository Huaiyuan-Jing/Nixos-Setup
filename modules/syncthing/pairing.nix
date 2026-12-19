{
  config,
  lib,
  pkgs,
  ...
}: let
  mesh = import ../mesh/mesh.nix;
  ignores = import ./ignores.nix;
  dataDir = "/home/hyjing";
  hostName = config.networking.hostName;
  ids = builtins.removeAttrs mesh.syncthingDeviceIds [hostName];
  hostPeers = builtins.filter (n: n != hostName) (builtins.attrNames mesh.hosts);
  deviceNames = hostPeers ++ builtins.attrNames mesh.externalDevices;
  # truenas is a stable external identity key, not an automatically granted role.
  codePeers =
    assert builtins.hasAttr "truenas" mesh.externalDevices || throw "Code sharing requires the truenas external Mesh identity";
    hostPeers ++ ["truenas"];
  folders = lib.mapAttrs (name: folder: {
    inherit (folder) id;
    path = "${dataDir}/${name}";
    devices = folder.devices or deviceNames;
    ignorePerms = true;
    ignorePatterns = ignores.${name};
    fsWatcherEnabled = true;
    # Fractional seconds: batch adjacent writes briefly, then pull immediately.
    fsWatcherDelayS = 0.03;
    pullerDelayS = 0;
    rescanIntervalS = folder.rescanIntervalS or 3600;
  }) {
    Documents.id = "default";
    Code = {
      id = "ajz7t-ucwpu";
      devices = codePeers;
      # A full walk takes several minutes; use it to catch missed events.
      rescanIntervalS = 6 * 3600;
    };
    CalibreLib.id = "wkcpg-nj4tv";
  };
  seedScript = lib.concatStringsSep "\n" (lib.mapAttrsToList (name: folder: let
    path = lib.escapeShellArg folder.path;
    seed = pkgs.writeText "stignore-${name}"
      (builtins.concatStringsSep "\n" folder.ignorePatterns + "\n");
  in ''
    if [ ! -d ${path} ]; then
      ${pkgs.coreutils}/bin/install -d -m0755 -o hyjing -g users ${path}
    fi
    ${pkgs.coreutils}/bin/install -m0644 -o hyjing -g users \
      ${seed} ${lib.escapeShellArg "${folder.path}/.stignore"}
  '') folders);
in {
  # Give bursty worktree creation and removal more event queue headroom.
  config.boot.kernel.sysctl."fs.inotify.max_queued_events" = 65536;

  # First scan may start before syncthing-init posts ignorePatterns.
  config.system.activationScripts."syncthing-ignores" = lib.stringAfter ["users"] seedScript;

  config.services.syncthing = {
    enable = true;
    user = "hyjing";
    group = "users";
    inherit dataDir;
    settings = {
      inherit folders;
      gui = {
        user = "hyjing";
        address = "127.0.0.1:8384";
      };
      devices = builtins.mapAttrs (_: id: {inherit id;}) ids;
    };
  };
}
