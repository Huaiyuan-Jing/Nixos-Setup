# Temporary safeguards for the SSD reinstall. Remove each hold only after
# restoring its runtime identity or accepting the new boot path.
{lib, ...}: {
  # Keep this installation's existing compatibility baseline, not the old SSD's.
  system.stateVersion = lib.mkForce "26.11";
  nix.gc.automatic = lib.mkForce false;

  boot.lanzaboote = {
    allowUnsigned = false;
    autoGenerateKeys.enable = false;
    autoEnrollKeys.enable = false;
  };

  # Use the verified Niri session by default; GNOME remains available in GDM.
  services.displayManager.defaultSession = "niri";
}
