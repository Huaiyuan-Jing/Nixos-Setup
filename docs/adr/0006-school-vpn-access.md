---
status: accepted
---

# School VPN: NetworkManager openconnect plugin fed by a script-minted cookie

Access to school VMs needs the university's OpenConnect VPN. The NetworkManager openconnect plugin never sees a password: it only accepts a pre-minted WebVPN cookie, the post-redirect gateway host and a certificate pin as `vpn.secrets` — normally produced by its GTK auth dialog, which niri does not run. So `scripts/vpn-up.sh` mints the cookie itself (`openconnect --authenticate`, credentials read from the pass entry `vpn/uiuc`, Duo second factor interactive) and injects it via `nmcli` just before connecting, so no secret ever touches the repository, argv, or a world-readable file. `scripts/vpn-down.sh` disconnects and wipes the secrets.

Considered options: the tunnel-all profile OpenConnect2 (rejected — routes all traffic, including tailnet and personal traffic, through the university); running openconnect directly without NetworkManager (rejected — split-tunnel routes and DNS would need hand-rolled scripts); declaring the connection via `networking.networkmanager.ensureProfiles` (rejected — NetworkManager forks any *edited* declarative profile into persistent storage and duplicates it on the next boot, which conflicts with per-session secret injection). The connection profile is therefore runtime state, created on first run by `vpn-up.sh`, in the same machine-local class as the Syncthing runtime config and niri `layout.kdl`.

Consequences: connecting always needs the Duo second factor (push by default, `sms`/`code` supported); the pass entry `vpn/uiuc` must exist on each host (NetID on line 1, campus password on line 2); if the school renames the auth group, the constant lives in exactly one place (`scripts/vpn-up.sh`); no firewall change is needed because the tunnel is outbound-only.
