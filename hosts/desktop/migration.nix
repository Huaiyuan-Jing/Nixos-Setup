# Temporary safeguards for the SSD reinstall. Remove each hold only after
# restoring its runtime identity or accepting the new boot path.
{lib, ...}: {
  # Keep this installation's existing compatibility baseline, not the old SSD's.
  system.stateVersion = lib.mkForce "26.11";
  nix.gc.automatic = lib.mkForce false;

  # No replacement mesh identities or SSH host keys during initial deployment.
  disabledModules = [../../modules/syncthing/pairing.nix];
  services.openssh.enable = lib.mkForce false;
  services.tailscale.enable = lib.mkForce false;
  boot.lanzaboote = {
    allowUnsigned = false;
    autoGenerateKeys.enable = false;
    autoEnrollKeys.enable = false;
  };

  # First persistent boot must retain an immediately usable fallback.
  services.displayManager.defaultSession = "gnome";
}
