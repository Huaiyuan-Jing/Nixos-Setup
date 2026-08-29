#!/usr/bin/env bash
# Disconnect from the school VPN and wipe the per-session vpn.secrets
# (gateway/cookie/cert pin) from the NetworkManager profile. See ADR 0006.
set -euo pipefail

CONNECTION="uiuc-vpn"

state=$(nmcli -g GENERAL.STATE connection show "$CONNECTION" 2>/dev/null || true)
if [[ "$state" == "activated" ]]; then
  nmcli connection down "$CONNECTION"
else
  echo "not connected" >&2
fi

# Overwrite the secrets dict with empty values. nmcli replaces the whole
# dict in one call and treats `vpn.secrets ""` as a no-op, so this is how
# a wipe works (verified empirically). Even without it the cookie would be
# expired server-side after the disconnect, but nothing live may sit at rest.
nmcli connection modify "$CONNECTION" vpn.secrets "gateway=,cookie=,gwcert=,resolve=" || true
