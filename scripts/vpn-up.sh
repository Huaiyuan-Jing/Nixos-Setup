#!/usr/bin/env bash
# Connect to the school VPN (OpenConnect, split tunnel). See ADR 0006.
#
# Usage: vpn-up.sh [push|sms|code]   (default: push)
#
# Flow:
#   1. read NetID (line 1) + campus password (line 2) from the pass entry
#      vpn/uiuc — if the entry is missing, set it up interactively
#   2. create the NetworkManager connection profile on first run (no secrets)
#   3. mint a WebVPN cookie with `openconnect --authenticate` — the NetID,
#      password and Duo answer go over a pipe, never argv
#   4. inject gateway/cookie/cert-pin into the connection as vpn.secrets
#   5. `nmcli connection up` — the plugin builds the tunnel and applies the
#      server-pushed split routes and DNS
#
# No root anywhere: `openconnect --authenticate` never opens a tun device,
# and the local polkit rule lets the networkmanager group drive NetworkManager.
set -euo pipefail

CONNECTION="uiuc-vpn"
GATEWAY="vpn.illinois.edu"
AUTHGROUP="OpenConnect1 (Split)"
PASS_ENTRY="vpn/uiuc"
DUPO_METHOD="${1:-push}"

case "$DUPO_METHOD" in
  push | sms | code) ;;
  *)
    echo "usage: vpn-up.sh [push|sms|code] (default: push)" >&2
    exit 1
    ;;
esac

# ── 1. credentials (auto-setup on first use) ──────────────────────────────
if ! pass show "$PASS_ENTRY" >/dev/null 2>&1; then
  if [[ ! -e ~/.password-store/.gpg-id ]]; then
    echo "password store is not initialized" >&2
    echo "run docs/runbooks/security-rotation.md once (pass + PGP setup), then re-run" >&2
    exit 1
  fi
  if [[ ! -t 0 ]]; then
    echo "missing pass entry '$PASS_ENTRY'" >&2
    echo "create it on a terminal:  pass insert -m $PASS_ENTRY" >&2
    echo "line 1 = NetID, line 2 = campus password" >&2
    exit 1
  fi
  echo "pass entry '$PASS_ENTRY' is not set — setting it up now."
  echo "  line 1 = NetID"
  echo "  line 2 = campus password"
  echo "  (finish with Ctrl+D)"
  pass insert -m "$PASS_ENTRY"
fi

creds=$(pass show "$PASS_ENTRY")
netid=$(sed -n 1p <<<"$creds")
password=$(sed -n 2p <<<"$creds")

if [[ -z "$netid" || -z "$password" ]]; then
  echo "pass entry '$PASS_ENTRY' is malformed" >&2
  echo "fix it with:  pass edit $PASS_ENTRY   (line 1 = NetID, line 2 = campus password)" >&2
  exit 1
fi

# ── 2. profile ────────────────────────────────────────────────────────────
if ! nmcli -g GENERAL.STATE connection show "$CONNECTION" >/dev/null 2>&1; then
  echo "creating NetworkManager profile '$CONNECTION' ..." >&2
  nmcli connection add type vpn vpn-type openconnect \
    connection.id "$CONNECTION" \
    connection.autoconnect no \
    vpn.data "gateway=$GATEWAY,protocol=anyconnect,useragent=AnyConnect" \
    ipv4.never-default true \
    ipv6.method ignore >/dev/null
fi

if [[ "$(nmcli -g GENERAL.STATE connection show "$CONNECTION")" == "activated" ]]; then
  echo "already connected" >&2
  exit 0
fi

# ── 3. mint the WebVPN cookie ─────────────────────────────────────────────
# Lines fed on stdin: NetID, campus password, then the Duo answer. "push"
# needs nothing more; "sms" and "code" need a code, which the server only
# reveals after we answer, so prompt for it while openconnect waits.
auth=$(
  {
    printf '%s\n%s\n' "$netid" "$password"
    case "$DUPO_METHOD" in
      push) printf '%s\n' "push" ;;
      sms)
        printf '%s\n' "sms"
        printf 'Duo code (wait for the SMS, then enter it): ' >/dev/tty
        read -rs duo_code </dev/tty
        printf '\n' >/dev/tty
        printf '%s\n' "$duo_code"
        ;;
      code)
        printf 'Duo one-time passcode: ' >/dev/tty
        read -rs duo_code </dev/tty
        printf '\n' >/dev/tty
        printf '%s\n' "$duo_code"
        ;;
    esac
  } | openconnect --protocol=anyconnect --useragent=AnyConnect \
    --authgroup="$AUTHGROUP" --authenticate "$GATEWAY"
) || {
  echo "authentication failed" >&2
  exit 1
}

cookie=$(sed -n "s/^COOKIE='\(.*\)'$/\1/p" <<<"$auth")
host=$(sed -n "s/^HOST='\(.*\)'$/\1/p" <<<"$auth")
fingerprint=$(sed -n "s/^FINGERPRINT='\(.*\)'$/\1/p" <<<"$auth")
resolve=$(sed -n "s/^RESOLVE='\(.*\)'$/\1/p" <<<"$auth")

if [[ -z "$cookie" || -z "$host" || -z "$fingerprint" ]]; then
  echo "unexpected openconnect output; not touching the connection" >&2
  exit 1
fi

# ── 4. inject per-session secrets ─────────────────────────────────────────
# One call only: nmcli *replaces* the whole vpn.secrets dict per invocation
# (verified empirically — sequential calls kept only the last key, which
# made the connection fail with "No valid secrets"). Values are comma-
# escaped because nmcli splits hash values on unescaped commas.
esc() { printf '%s' "${1//,/\\,}"; }
secrets="gateway=$(esc "$host"),cookie=$(esc "$cookie"),gwcert=$(esc "$fingerprint")"
if [[ -n "$resolve" ]]; then
  secrets+=",resolve=$(esc "$resolve")"
fi
nmcli connection modify "$CONNECTION" vpn.secrets "$secrets"

# ── 5. connect ────────────────────────────────────────────────────────────
nmcli connection up "$CONNECTION"
