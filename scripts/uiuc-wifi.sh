#!/usr/bin/env bash
# Rotate the UIUC campus password across this Host's WiFi profiles.
# See docs/runbooks/security-rotation.md ("Rotate the UIUC password").
#
# Usage: uiuc-wifi.sh [pause|apply|resume|verify]
#
#   pause   disable autoconnect on the campus profiles — a stale secret must
#           not keep retrying (every failed login extends the account lockout)
#   apply   push `pass vpn/uiuc` line 2 plus server-certificate validation into
#           every campus profile (the password lives in one place: pass)
#   resume  re-enable autoconnect (only after `verify` succeeded)
#   verify  connect once and check wpa_supplicant for a successful EAP-MSCHAPV2
#           (forces a fresh EAP exchange and restores the prior autoconnect)
#
# Profile *names* differ per Host (framework: `eduroam`, desktop:
# `eduroam-manual`), so profiles are discovered by SSID, not by name. The
# password never touches the repository or argv beyond the nmcli call itself.
set -euo pipefail

SSIDS=(IllinoisNet eduroam) # campus SSIDs with 802.1X credentials
PASS_ENTRY="vpn/uiuc"       # line 1 = NetID, line 2 = campus password
CA_CERT="/etc/ssl/certs/ca-bundle.crt"
DOMAIN_SUFFIX="wireless.illinois.edu" # RADIUS presents CN=wireless.illinois.edu

usage() {
  sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
}

# Connection names whose SSID is one of $SSIDS. `connection show` lists no
# SSID field, so read it per WiFi profile.
campus_profiles() {
  local name type ssid s
  while IFS=: read -r name type; do
    [[ "$type" == "802-11-wireless" ]] || continue
    ssid=$(nmcli -g 802-11-wireless.ssid connection show "$name" 2>/dev/null) || continue
    # JoinNow EAP-TLS profiles use a device certificate, not the campus password.
    [[ $(nmcli -g 802-1x.eap connection show "$name") != tls ]] || continue
    for s in "${SSIDS[@]}"; do
      if [[ "$ssid" == "$s" ]]; then
        printf '%s\n' "$name"
        break
      fi
    done
  done < <(nmcli -t -f NAME,TYPE connection show)
}

require_profiles() {
  if [[ ${#profiles[@]} -eq 0 ]]; then
    echo "no password-based campus WiFi profile on this Host (JoinNow EAP-TLS profiles are excluded)" >&2
    exit 1
  fi
}

mapfile -t profiles < <(campus_profiles)

case "${1:-}" in
  pause)
    require_profiles
    for p in "${profiles[@]}"; do
      nmcli connection modify "$p" connection.autoconnect no
      echo "paused: $p"
    done
    ;;
  apply)
    require_profiles
    creds=$(pass show "$PASS_ENTRY") || {
      echo "cannot read pass entry '$PASS_ENTRY'" >&2
      exit 1
    }
    password=$(sed -n 2p <<<"$creds")
    if [[ -z "$password" ]]; then
      echo "pass entry '$PASS_ENTRY' is malformed (line 2 = campus password)" >&2
      exit 1
    fi
    for p in "${profiles[@]}"; do
      nmcli connection modify "$p" \
        802-1x.password "$password" \
        802-1x.ca-cert "$CA_CERT" \
        802-1x.domain-suffix-match "$DOMAIN_SUFFIX"
      echo "updated: $p"
    done
    ;;
  resume)
    require_profiles
    for p in "${profiles[@]}"; do
      nmcli connection modify "$p" connection.autoconnect yes
      echo "resumed: $p"
    done
    ;;
  verify)
    require_profiles
    target="${profiles[0]}"
    # An already-active profile reports success without re-authenticating, so
    # force a fresh EAP exchange. autoconnect is parked meanwhile so NM does not
    # race us, and restored to its prior value on the way out.
    prev_autoconnect=$(nmcli -g connection.autoconnect connection show "$target")
    nmcli connection modify "$target" connection.autoconnect no
    if [[ "$(nmcli -g GENERAL.STATE connection show "$target")" == "activated" ]]; then
      nmcli connection down "$target" || true
    fi
    mark=$(date '+%Y-%m-%d %H:%M:%S')
    echo "connecting to '$target' ..." >&2
    rc=0
    if timeout 60 nmcli connection up "$target"; then
      if ! journalctl -u wpa_supplicant -n 1 >/dev/null 2>&1; then
        echo "note: cannot read the system journal — a successful connect is the only evidence" >&2
      # `grep -q` would close the pipe early and trip `pipefail` with SIGPIPE,
      # so read the whole (small, time-boxed) window.
      elif journalctl -u wpa_supplicant --since "$mark" --no-pager 2>/dev/null |
        grep 'EAP-MSCHAPV2: Authentication succeeded' >/dev/null; then
        echo "verified: $target"
      else
        echo "no 'EAP-MSCHAPV2: Authentication succeeded' for '$target' — wait for the reset to sync, do not retry" >&2
        rc=1
      fi
    else
      echo "connection to '$target' failed" >&2
      rc=1
    fi
    nmcli connection modify "$target" connection.autoconnect "$prev_autoconnect"
    exit "$rc"
    ;;
  *)
    usage
    exit 1
    ;;
esac
