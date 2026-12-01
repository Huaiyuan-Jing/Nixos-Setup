{lib, ...}: let
  volumes = [
    "luks-eea43008-dfd9-42ce-ae2f-d0bf2c2b2aad" # Btrfs root, home and nix
    "luks-cbc03811-f301-4d40-bfd6-8a193398ec3d" # disk swap
  ];
in {
  # Enroll both LUKS2 volumes locally with SHA-256 PCR 0 + 7 and no PIN.
  # Keep the passphrase slots: a firmware or Secure Boot change may break unsealing.
  boot.initrd.systemd.tpm2.enable = true;
  boot.initrd.luks.devices = lib.genAttrs volumes (_: {
    crypttabExtraOpts = ["tpm2-device=auto"];
  });

  specialisation.disk-passphrase.configuration = {
    boot.initrd.systemd.tpm2.enable = lib.mkForce false;
    boot.initrd.luks.devices = lib.genAttrs volumes (_: {
      crypttabExtraOpts = lib.mkForce [];
    });
  };
}
