#!/usr/bin/env bash
# Disconnect the UIUC VPN and clear session data (ADR 0006).
set -euo pipefail

CONNECTION="uiuc-vpn"

state=$(nmcli -g GENERAL.STATE connection show "$CONNECTION" 2>/dev/null || true)
if [[ "$state" == "activated" ]]; then
  nmcli connection down "$CONNECTION"
else
  echo "not connected" >&2
fi

# Explicit empty values are required: nmcli treats `vpn.secrets ""` as a no-op.
nmcli connection modify "$CONNECTION" vpn.secrets "gateway=,cookie=,gwcert=,resolve=" || true
