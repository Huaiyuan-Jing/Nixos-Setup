{...}: {
  # Token enrollment is local LUKS2 state. Without a matching TPM policy
  # cryptsetup must still offer the existing passphrase (no headless mode).
  boot.initrd.systemd.tpm2.enable = true;
  # Available offline after booting a recovery generation. Enrollment is
  # deliberately not repeated by activation scripts.
  environment.etc."desktop-storage/tpm-policy.txt".text = ''
    Desktop LUKS2 TPM policy: SHA-256 PCR 0 + 7, without a PIN.
    PCR 0 measures platform firmware; PCR 7 measures Secure Boot policy.
    Kernel/initrd changes are not pinned. Other trusted signed boot environments
    with the same measurements can satisfy this policy. Keep Secure Boot on.
    Firmware updates, Secure Boot key changes or TPM replacement may require
    the original LUKS passphrase. Do not clear slots to troubleshoot a prompt.
    On 2026-11-29 root and swap each passed a test using the 0+7 token alone.
    Inspect the actual tokens on a replacement drive; Nix does not enroll them.
  '';
  boot.initrd.luks.devices = {
    "luks-4470f558-edfb-46f3-90fe-4e6de5fd28ea".crypttabExtraOpts = ["tpm2-device=auto"];
    "luks-661d3ac9-7c48-4d1b-ac8a-37e4d5b65449".crypttabExtraOpts = ["tpm2-device=auto"];
  };
}
