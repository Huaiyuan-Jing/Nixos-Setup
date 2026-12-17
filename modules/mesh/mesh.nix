let
  mesh = builtins.fromJSON (builtins.readFile ./mesh.json);
  overlap = builtins.attrNames (builtins.intersectAttrs mesh.hosts mesh.externalDevices);
in
  assert overlap == [] || throw "Host and external device names overlap: ${builtins.concatStringsSep ", " overlap}";
  mesh
  // {
    syncthingDeviceIds = builtins.mapAttrs (_: v: v.syncthingId) (mesh.hosts // mesh.externalDevices);
  }
