# Run with `zsh -f tests/zsh/update.zsh`; no fetch, sudo, or switch is performed.
set -eu
source "${0:A:h:h:h}/modules/zsh/zshrc.zsh"

scratch=$(mktemp -d)
trap 'rm -r -- "$scratch"' EXIT
HOME=$scratch
XDG_STATE_HOME=$scratch/state
mkdir "$HOME/Nixos-Setup"
trace=$scratch/trace
remote=$scratch/remote
active=$scratch/active
print old >"$remote"
print /nix/store/old-system >"$active"

jj() {
  case "$*" in
    ('log -r ::@ & conflicts() '*) ;;
    ('log -r master@origin '*) cat "$remote" ;;
    ('rebase -d master@origin') ;;
    ('diff -- flake.lock') if [[ $dirty == yes ]]; then print 'lock diff'; fi ;;
    ('commit -m '*|'bookmark move master --to @-') print -r -- "$1" >>"$trace" ;;
    (*) print -u2 -r -- "Unexpected jj command: $*"; return 99 ;;
  esac
}
pass() { return 1; }
hostname() { print desktop; }
nix() {
  case "$*" in
    ('flake update') ;;
    ('eval --raw .#nixosConfigurations.desktop.config.system.build.toplevel.outPath')
      print -r -- /nix/store/target-system ;;
    (*) print -u2 -r -- "Unexpected nix command: $*"; return 99 ;;
  esac
}
readlink() {
  [[ "$*" == '-f -- /run/current-system' ]] || return 99
  cat "$active"
}
_update_retry() {
  case "$*" in
    ('jj git fetch') print new >"$remote" ;;
    ('jj git push') print push >>"$trace" ;;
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

dirty=no can_switch=no moves_link_on_failure=no
check_update 'failed activation exits nonzero' 1 switch
can_switch=yes
check_update 'retry still switches an inactive target after the fetch was recorded' 0 switch
check_update 'unchanged active system is not switched' 0 ''
print /nix/store/old-system >"$active"
can_switch=no moves_link_on_failure=yes
check_update 'activation can fail after moving the active system link' 1 switch
can_switch=yes moves_link_on_failure=no
check_update 'retry switches even if the failed activation already moved the link' 0 switch
check_update 'successful retry clears the pending activation' 0 ''
dirty=yes can_switch=no
check_update 'failed activation does not commit or push a changed lockfile' 1 switch
can_switch=yes
check_update 'changed lockfile is pushed only after successful activation' 0 $'switch\ncommit\nbookmark\npush'
