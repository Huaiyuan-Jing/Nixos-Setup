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

# --- _rebuild_host (sudo and script stubbed; no real sudo can run) ------------

# Skip the 5-second retry pauses; the keepalive tests above needed the real one.
sleep() { :; }
# The pre-change _rebuild_host ran `script -qec "sudo nixos-rebuild …"`; this
# stub keeps any direct script call from reaching the real sudo.
script() { print -r -- "script $*" >>"$scratch/direct-script"; return 1; }
calls=0
sudo() {
  calls=$(( calls + 1 ))
  print -rl -- "$@" >"$scratch/call.$calls"
  print -r -- "${argv[-1]:h} $(stat -c %a -- "${argv[-1]:h}")" >>"$scratch/logdirs"
  print -r -- "$rebuild_output" >"${argv[-1]}"
  return $rebuild_rc
}
reset_rebuild() {
  calls=0
  rm -f -- "$scratch"/call.*(N) "$scratch/logdirs"
}
call_arg() {
  local -a args=("${(@f)$(<"$scratch/call.$1")}")
  print -r -- "${args[$2]}"
}
expected=(nixos-rebuild switch --flake .#desktop)
expected_cmd=${(j: :)${(@q)expected}}

runs_sudo_outside_script() {
  local dir mode
  [[ $rc == 0 && $calls == 1 ]] || return 1
  [[ $(call_arg 1 1) == -- && $(call_arg 1 2) == script && $(call_arg 1 3) == -qec ]] || return 1
  [[ $(call_arg 1 4) == "$expected_cmd" ]] || return 1
  read -r dir mode <"$scratch/logdirs"
  [[ $mode == 700 && $dir != "${TMPDIR:-/tmp}" && ! -e $dir ]]
}
reset_rebuild
rebuild_output='' rebuild_rc=0
rc=0
_rebuild_host '.#desktop' >/dev/null 2>&1 || rc=$?
check 'rebuild runs sudo outside script with the quoted nixos-rebuild command' runs_sudo_outside_script

retries_with_fallback_last() {
  local i
  [[ $rc != 0 && $calls == 4 ]] || return 1
  for i in 1 2 3; do
    [[ $(call_arg $i 4) != *--fallback* ]] || return 1
  done
  [[ $(call_arg 4 4) == *' --fallback' ]]
}
reset_rebuild
rebuild_output='Could not resolve host: cache.nixos.org' rebuild_rc=1
rc=0
_rebuild_host '.#desktop' >/dev/null 2>&1 || rc=$?
check 'rebuild retries transient failures and adds --fallback only on the last attempt' retries_with_fallback_last
[[ ! -e $scratch/logdirs ]] || cat "$scratch/logdirs" >>"$scratch/failure-logdirs"

stops_at_once() { [[ $rc != 0 && $calls == 1 ]]; }
reset_rebuild
rebuild_output='error: attribute missing' rebuild_rc=1
rc=0
_rebuild_host '.#desktop' >/dev/null 2>&1 || rc=$?
check 'rebuild stops at once on a non-transient failure' stops_at_once
[[ ! -e $scratch/logdirs ]] || cat "$scratch/logdirs" >>"$scratch/failure-logdirs"

removes_failure_logdirs() {
  local dir mode
  [[ -s $scratch/failure-logdirs ]] || return 1
  while read -r dir mode; do
    [[ ! -e $dir ]] || return 1
  done <"$scratch/failure-logdirs"
}
check 'rebuild removes its private log directory on failure' removes_failure_logdirs
check 'rebuild never calls script directly' [ ! -e "$scratch/direct-script" ]

plain_timeline() {
  local stage_start=0
  local text=$(NO_COLOR=1 _update_step 'Activate')
  [[ $text == *Activate* && $text != *$'\e'* ]]
}
check 'plain timeline keeps the stage name without ANSI escapes' plain_timeline

if (( failures > 0 )); then
  print -u2 -r -- "$failures check(s) failed"
  exit 1
fi
