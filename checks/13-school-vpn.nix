# checks/13-school-vpn.nix
# Pins the school VPN decision (ADR 0006): the connection runs through the
# NetworkManager openconnect plugin on both hosts, the gateway/protocol stay
# fixed, vpn-up.sh mints the WebVPN cookie itself (split-tunnel auth group
# pinned), and no credential-shaped literal may appear in the module or the
# connect scripts — the secrets path is pass -> pipe -> nmcli, never the repo.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  vpnModule = builtins.readFile ../modules/vpn/school.nix;
  vpnUp = builtins.readFile ../scripts/vpn-up.sh;
  vpnDown = builtins.readFile ../scripts/vpn-down.sh;
  all = vpnModule + vpnUp + vpnDown;

  lines = s: builtins.filter builtins.isString (builtins.split "\n" s);
  anyLineMatches = s: pattern: lib.any (l: builtins.match pattern l != null) (lines s);
  contains = s: needle: anyLineMatches s (".*" + needle + ".*");

  assertHost = host: name:
    lib.assertMsg (lib.any (p: p.pname == "NetworkManager-openconnect") host.config.networking.networkmanager.plugins)
    "${name}: the NetworkManager openconnect plugin must be installed"
    && lib.assertMsg (lib.any (p: p.pname == "openconnect") host.config.environment.systemPackages)
    "${name}: openconnect must be installed for scripts/vpn-up.sh";

  fileChecks =
    lib.assertMsg (contains vpnUp "vpn\\.illinois\\.edu")
    "scripts/vpn-up.sh must pin the fixed gateway"
    && lib.assertMsg (contains vpnUp "protocol=anyconnect")
    "scripts/vpn-up.sh must pin the anyconnect protocol"
    && lib.assertMsg (contains vpnUp "OpenConnect1 \\(Split\\)")
    "scripts/vpn-up.sh must pin the split-tunnel auth group"
    && lib.assertMsg (contains vpnUp "--authenticate")
    "scripts/vpn-up.sh must mint the WebVPN cookie with openconnect --authenticate"
    && lib.assertMsg (contains vpnUp "--authgroup=")
    "scripts/vpn-up.sh must pass the auth group explicitly (no GUI auth dialog)"
    && lib.assertMsg (!anyLineMatches all ".*[A-Za-z0-9+/=]{40,}.*")
    "no credential-shaped literals allowed in the vpn module or scripts";
in
  c.runCheck "13-school-vpn" (fileChecks
    && lib.foldl' (acc: host: acc && assertHost host host.config.networking.hostName) true (lib.attrValues hosts))
