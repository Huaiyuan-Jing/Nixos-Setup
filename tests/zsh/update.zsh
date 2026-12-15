# Run with `zsh -f tests/zsh/update.zsh`; no fetch, sudo, or switch is performed.
set -eu
source "${0:A:h:h:h}/modules/zsh/zshrc.zsh"
zmodload zsh/system

scratch=$(mktemp -d)
trap 'rm -r -- "$scratch"' EXIT
HOME=$scratch
XDG_STATE_HOME=$scratch/state
mkdir "$HOME/Nixos-Setup"
trace=$scratch/trace
remote=$scratch/remote
active=$scratch/active
ticks=$scratch/ticks
print old >"$remote"
print /nix/store/old-system >"$active"
: >"$ticks"

jj() {
  case "$*" in
    ('log -r ::@ & conflicts() '*) if [[ $conflicted == yes ]]; then print deadbeef; fi ;;
    ('log -r master@origin '*) cat "$remote" ;;
    ('rebase -d master@origin') ;;
    ('diff -- flake.lock') if [[ $dirty == yes ]]; then print 'lock diff'; fi ;;
    ('commit -m '*|'bookmark move master --to @-') print -r -- "$1" >>"$trace" ;;
    (*) print -u2 -r -- "Unexpected jj command: $*"; return 99 ;;
  esac
}
sudo() { print -r -- "sudo $*" >>"$trace"; [[ $sudo_ok == yes ]]; }
gh() { print -r -- "gh $*" >>"$trace"; [[ $gh_ok == yes ]]; }
pass() { print -r -- "pass $*" >>"$trace"; return 1; }
hostname() { print desktop; }
nix() {
  case "$*" in
    ('flake update') ;;
    ('eval --raw .#nixosConfigurations.desktop.config.system.build.toplevel --apply '*)
      print -rl -- /nix/store/target-system /nix/store/target-system.drv ;;
    (*) print -u2 -r -- "Unexpected nix command: $*"; return 99 ;;
  esac
}
readlink() {
  [[ "$*" == '-f -- /run/current-system' ]] || return 99
  cat "$active"
}
_update_retry() {
  case "$*" in
    ('jj git fetch') print fetch >>"$trace"; print new >"$remote" ;;
    ('jj git push') print -r -- "push prompt=${GIT_TERMINAL_PROMPT-unset} askpass=${GIT_ASKPASS-unset}" >>"$trace"
      [[ ${push_ok-yes} == yes ]] ;;
    (*) return 99 ;;
  esac
}
_rebuild_host() {
  print switch >>"$trace"
  if [[ $moves_link_on_failure == yes ]]; then
    print /nix/store/target-system >"$active"
  fi
  [[ $can_switch == yes ]] || return 1
  print /nix/store/target-system >"$active"
}
_update_sudo_keepalive() {
  # $1 must be update's subshell, i.e. this background job's parent; zsh
  # expands `cmd "$sysparams[pid]" &` after forking, which would pass the
  # job's own pid and defeat the liveness check.
  print -r -- "$1 $sysparams[ppid]" >"$scratch/keepalive-arg"
  print started >>"$ticks"
  while sleep 0.05; do print tick >>"$ticks"; done
}

check_update() {
  local label=$1 expected_status=$2 expected_trace=$3 rc=0 actual
  : >"$trace"
  update >"$scratch/log" 2>&1 || rc=$?
  actual=$(cat "$trace")
  if [[ $rc != "$expected_status" || $actual != "$expected_trace" ]]; then
    print -u2 -r -- "FAIL: $label (status=$rc, trace=${actual:-empty})"
    cat "$scratch/log" >&2
    return 1
  fi
  print -r -- "PASS: $label"
}

# The keepalive stub ticks every 50 ms while it runs; once update has returned,
# the tick count must stop growing.
check_keepalive_stopped() {
  local label=$1 before after
  if ! grep -q started "$ticks"; then
    print -u2 -r -- "FAIL: $label (keepalive never started)"
    return 1
  fi
  sleep 0.2
  before=$(wc -l <"$ticks")
  sleep 0.2
  after=$(wc -l <"$ticks")
  if [[ $before != "$after" ]]; then
    print -u2 -r -- "FAIL: $label (ticks grew from $before to $after)"
    return 1
  fi
  print -r -- "PASS: $label"
}

prelude=$'sudo -v\npass show nix/github-token\ngh auth token --hostname github.com\nfetch'
sudo_ok=yes gh_ok=yes conflicted=no
dirty=no can_switch=no moves_link_on_failure=no

: >"$trace"
update --help >"$scratch/help"
grep -q -- '--diff' "$scratch/help"
for arg in --typo '--diff bad' '--history -1' '--last --diff' record preview; do
  if update ${=arg} >"$scratch/query" 2>&1; then
    print -u2 "FAIL: accepted $arg"
    exit 1
  fi
done
[[ ! -s "$trace" ]]
print 'PASS: queries cannot fall through to update'
_update_report() {
  print -r -- "$*" >>"$scratch/reports"
  case $1 in
    generation) print 33 ;;
    preview|record) return 1 ;; # Reporting failures must never alter update's result.
  esac
}

conflicted=yes
check_update 'conflicts stop update before asking for sudo' 1 ''
conflicted=no
sudo_ok=no
check_update 'failed sudo authorization stops before reading secrets or fetching' 1 'sudo -v'
sudo_ok=yes

check_update 'failed activation exits nonzero' 1 "$prelude"$'\nswitch'
grep -q '^preview /nix/store/target-system.drv$' "$scratch/reports"
if grep -q '^record ' "$scratch/reports"; then exit 1; fi
check_keepalive_stopped 'sudo keepalive stops when update fails'
can_switch=yes
check_update 'retry still switches an inactive target after the fetch was recorded' 0 "$prelude"$'\nswitch'
grep -q '^record /nix/store/old-system /nix/store/target-system 33 .*unchanged' "$scratch/reports"
: >"$scratch/reports"
check_update 'unchanged active system is not switched' 0 "$prelude"
[[ ! -s "$scratch/reports" ]]
grep -q 'up to date' "$scratch/log"
print /nix/store/old-system >"$active"
can_switch=no moves_link_on_failure=yes
check_update 'activation can fail after moving the active system link' 1 "$prelude"$'\nswitch'
can_switch=yes moves_link_on_failure=no
check_update 'retry switches even if the failed activation already moved the link' 0 "$prelude"$'\nswitch'
check_update 'successful retry clears the pending activation' 0 "$prelude"

print /nix/store/old-system >"$active"
gh_ok=no
check_update 'missing gh login warns but does not stop the update' 0 "$prelude"$'\nswitch'
grep -q 'gh auth login' "$scratch/log" || { print -u2 -r -- 'FAIL: gh warning names gh auth login'; cat "$scratch/log" >&2; exit 1; }
print -r -- 'PASS: gh warning names gh auth login'
gh_ok=yes

dirty=yes can_switch=no
check_update 'failed activation does not commit or push a changed lockfile' 1 "$prelude"$'\nswitch'
can_switch=yes
check_update 'changed lockfile is pushed only after successful activation, without prompts' 0 "$prelude"$'\nswitch\ncommit\nbookmark\npush prompt=0 askpass='
check_keepalive_stopped 'sudo keepalive stops when update succeeds'
grep -q '^record .*pushed' "$scratch/reports"
push_ok=no
check_update 'push failure records successful switch without masking failure' 1 "$prelude"$'\nswitch\ncommit\nbookmark\npush prompt=0 askpass='
grep -q '^record .*push failed' "$scratch/reports"

read -r keepalive_arg keepalive_parent <"$scratch/keepalive-arg"
if [[ $keepalive_arg != "$keepalive_parent" ]]; then
  print -u2 -r -- "FAIL: keepalive watches the update subshell (got pid $keepalive_arg, parent is $keepalive_parent)"
  exit 1
fi
print -r -- 'PASS: keepalive watches the update subshell'
