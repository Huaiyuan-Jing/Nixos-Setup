{lib, pkgs, volumes}: {
  # Only the initrd differs. Reuse this host's already configured package set
  # instead of instantiating nixpkgs and all its overlays again for recovery.
  _module.args.pkgs = lib.mkForce pkgs;
  boot.initrd.systemd.tpm2.enable = lib.mkForce false;
  boot.initrd.luks.devices = lib.genAttrs volumes (_: {
    crypttabExtraOpts = lib.mkForce [];
  });
}
