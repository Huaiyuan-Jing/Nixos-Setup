{lib, pkgs, utils, ...}: let
  root = "luks-4470f558-edfb-46f3-90fe-4e6de5fd28ea";
  samsung = "luks-65f09b42-5dfe-49ec-8b92-f3977a9c01e2";
  swap = "luks-661d3ac9-7c48-4d1b-ac8a-37e4d5b65449";
  unlockUnits = map (name: "systemd-cryptsetup@${utils.escapeSystemdPath name}.service") [root samsung];
in {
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
    ${root}.crypttabExtraOpts = ["tpm2-device=auto"];
    ${swap}.crypttabExtraOpts = ["tpm2-device=auto"];
    ${samsung} = {
      device = "/dev/disk/by-uuid/65f09b42-5dfe-49ec-8b92-f3977a9c01e2";
      crypttabExtraOpts = ["tpm2-device=auto"];
    };
  };

  boot.initrd.systemd.services.desktop-pool-ready = {
    description = "Discover unlocked Btrfs members before mounting Desktop root";
    requiredBy = ["sysroot.mount"];
    before = ["sysroot.mount"];
    requires = unlockUnits;
    after = unlockUnits;
    unitConfig.DefaultDependencies = false;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = [
        "${pkgs.btrfs-progs}/bin/btrfs device scan"
        "${pkgs.btrfs-progs}/bin/btrfs device ready /dev/mapper/${root}"
      ];
    };
  };

  # Recovery must discover both members, even when the TPM is unavailable.
  specialisation.pool-passphrase.configuration = {
    boot.initrd.systemd.tpm2.enable = lib.mkForce false;
    boot.initrd.luks.devices = lib.genAttrs [root samsung swap] (_: {
      crypttabExtraOpts = lib.mkForce [];
    });
  };
}
