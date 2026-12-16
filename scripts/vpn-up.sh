#!/usr/bin/env bash
# vpn-up.sh [push|sms|code] — UIUC split tunnel via NetworkManager (ADR 0006).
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

# Prompt for a Duo code only after submitting the chosen method.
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

# nmcli replaces the whole dictionary and splits values on unescaped commas.
esc() { printf '%s' "${1//,/\\,}"; }
secrets="gateway=$(esc "$host"),cookie=$(esc "$cookie"),gwcert=$(esc "$fingerprint")"
if [[ -n "$resolve" ]]; then
  secrets+=",resolve=$(esc "$resolve")"
fi
nmcli connection modify "$CONNECTION" vpn.secrets "$secrets"

nmcli connection up "$CONNECTION"
