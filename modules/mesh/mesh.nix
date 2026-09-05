let
  mesh = builtins.fromJSON (builtins.readFile ./mesh.json);
in
  mesh
  // {
    # Every Syncthing device the mesh knows: registered hosts + external devices.
    syncthingDeviceIds = (builtins.mapAttrs (_: v: v.syncthingId) mesh.hosts)
      // (builtins.mapAttrs (_: v: v.syncthingId) mesh.externalDevices);
  }
