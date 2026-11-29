{...}: {
  # Token enrollment is local LUKS2 state. Without a matching TPM policy
  # cryptsetup must still offer the existing passphrase (no headless mode).
  boot.initrd.systemd.tpm2.enable = true;
  boot.initrd.luks.devices = {
    "luks-4470f558-edfb-46f3-90fe-4e6de5fd28ea".crypttabExtraOpts = ["tpm2-device=auto"];
    "luks-661d3ac9-7c48-4d1b-ac8a-37e4d5b65449".crypttabExtraOpts = ["tpm2-device=auto"];
  };
}
