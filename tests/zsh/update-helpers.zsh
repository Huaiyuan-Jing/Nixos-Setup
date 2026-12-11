# Run with `zsh -f tests/zsh/update-helpers.zsh`; no fetch, sudo, or switch is performed.
# Every sudo call below hits a stub function, never the real binary.
set -eu
source "${0:A:h:h:h}/modules/zsh/zshrc.zsh"

scratch=$(mktemp -d)
trap 'rm -r -- "$scratch"' EXIT
failures=0

check() {
  local label=$1
  shift
  if "$@"; then
    print -r -- "PASS: $label"
  else
    print -u2 -r -- "FAIL: $label"
    failures=$(( failures + 1 ))
  fi
}

# --- _update_sudo_keepalive (needs the real sleep) ---------------------------

sudo() { print -r -- "$*" >>"$scratch/sudo"; }

refreshes_each_interval() {
  [[ -s $scratch/sudo ]] || return 1
  local -a lines=("${(@f)$(<"$scratch/sudo")}")
  local line
  (( ${#lines} >= 2 )) || return 1
  for line in "${lines[@]}"; do
    [[ $line == '-n -v' ]] || return 1
  done
}

sleep 30 &
parent=$!
_update_sudo_keepalive "$parent" 0.1 &
keepalive=$!
sleep 0.35
kill "$keepalive" "$parent" 2>/dev/null || true
wait "$keepalive" 2>/dev/null || true
wait "$parent" 2>/dev/null || true
check 'keepalive refreshes sudo non-interactively each interval' refreshes_each_interval

sleep 30 &
parent=$!
_update_sudo_keepalive "$parent" 0.1 &
keepalive=$!
sleep 0.25
if kill -0 "$keepalive" 2>/dev/null; then alive_before=yes; else alive_before=no; fi
kill "$parent"
wait "$parent" 2>/dev/null || true
sleep 0.3
if kill -0 "$keepalive" 2>/dev/null; then alive_after=yes; else alive_after=no; fi
kill "$keepalive" 2>/dev/null || true
check 'keepalive exits when its parent is gone' [ "$alive_before:$alive_after" = yes:no ]

sudo() { return 1; }
sleep 30 &
parent=$!
_update_sudo_keepalive "$parent" 0.1 &
keepalive=$!
sleep 0.3
if kill -0 "$keepalive" 2>/dev/null; then alive=yes; else alive=no; fi
rc=0
wait "$keepalive" 2>/dev/null || rc=$?
kill "$parent" 2>/dev/null || true
wait "$parent" 2>/dev/null || true
check 'keepalive exits when the sudo refresh fails' [ "$alive:$rc" = no:1 ]

# --- _update_is_transient ----------------------------------------------------

is_transient() { print -r -- "$1" | _update_is_transient; }
is_not_transient() { ! is_transient "$1"; }

transient_lines=(
  "fatal: unable to access 'https://github.com/Huaiyuan-Jing/Nixos-Setup.git/': Could not resolve host: github.com"
  'ssh: Could not resolve hostname codeberg.org: Temporary failure in name resolution'
  "fatal: unable to access 'x': Failed to connect to github.com port 443 after 3 ms: Couldn't connect to server"
  "fatal: unable to access 'x': Operation timed out after 300000 milliseconds with 0 bytes received"
  "fatal: unable to access 'x': The requested URL returned error: 503"
  "fatal: unable to access 'x': gnutls_handshake() failed: Error in the pull function."
  "fatal: unable to access 'x': OpenSSL SSL_connect: SSL_ERROR_SYSCALL in connection to github.com:443"
  'error: RPC failed; curl 92 HTTP/2 stream 5 was not closed cleanly: CANCEL (err 8)'
)
permanent_lines=(
  'remote: Permission to Huaiyuan-Jing/Nixos-Setup.git denied to someone.'
  "fatal: unable to access 'x': The requested URL returned error: 403"
  "fatal: could not read Username for 'https://github.com': terminal prompts disabled"
  "fatal: Authentication failed for 'https://github.com/Huaiyuan-Jing/Nixos-Setup.git/'"
)
for line in "${transient_lines[@]}"; do
  check "transient: $line" is_transient "$line"
done
for line in "${permanent_lines[@]}"; do
  check "not transient: $line" is_not_transient "$line"
done

if (( failures > 0 )); then
  print -u2 -r -- "$failures check(s) failed"
  exit 1
fi
