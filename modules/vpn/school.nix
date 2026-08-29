# modules/vpn/school.nix
# School OpenConnect VPN (split tunnel), both hosts. See ADR 0006.
#
# The NetworkManager openconnect plugin never handles a password itself: it
# needs a per-session WebVPN cookie (plus gateway host and cert pin) as
# vpn.secrets, which its GTK auth dialog normally mints. niri has no such
# dialog, so scripts/vpn-up.sh mints the cookie with `openconnect
# --authenticate` (credentials from pass, Duo interactive) and injects it via
# nmcli before connecting. scripts/vpn-down.sh disconnects and wipes the
# secrets; between runs the only residue is an expired cookie in a root-only
# keyfile, same protection class as /etc/shadow.
#
# The connection profile is runtime state (created by vpn-up.sh on first
# run), deliberately not networking.networkmanager.ensureProfiles:
# NetworkManager forks any *edited* declarative profile into persistent
# storage, which duplicates the profile on the next boot (see the ensureProfiles
# option docs). Runtime state follows the repo's machine-local pattern
# (niri layout.kdl, Syncthing runtime config).
#
# No firewall change: VPN traffic is outbound-only, and the allowlist in
# modules/system/security/exposure.nix only governs inbound.
# checks/13-school-vpn.nix pins these decisions.
{
  pkgs,
  ...
}: {
  networking.networkmanager.plugins = [pkgs.networkmanager-openconnect];

  environment.systemPackages = [
    # Used by scripts/vpn-up.sh to mint the WebVPN cookie (--authenticate).
    pkgs.openconnect
  ];
}
