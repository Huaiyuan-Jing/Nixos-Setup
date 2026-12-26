# Run with `zsh -f tests/zsh/update.zsh`; no fetch, sudo, or switch is performed.
set -eu
source "${0:A:h:h:h}/modules/zsh/zshrc.zsh"
zmodload zsh/system

scratch=$(mktemp -d)
trap 'rm -r -- "$scratch"' EXIT
HOME=$scratch
_update_repo="$HOME/test checkout"
XDG_STATE_HOME=$scratch/state
export XDG_CACHE_HOME=$scratch/cache
real_candidate=("${_update_candidate_cmd[@]}")
mkdir "$_update_repo"
mock_publication() {
  if [[ $1 == check-publication ]]; then
    [[ ${publication_ok-yes} == yes ]]
  else
    "${real_candidate[@]}" "$@"
  fi
}
_update_candidate_cmd=(mock_publication)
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
sudo() {
  if [[ $* == '-- nixos-rebuild switch --store-path /nix/store/target-system' ]]; then
    activate
  else
    print -r -- "sudo $*" >>"$trace"
    [[ $sudo_ok == yes ]]
  fi
}
gh() { print -r -- "gh $*" >>"$trace"; [[ $gh_ok == yes ]]; }
pass() { print -r -- "pass $*" >>"$trace"; [[ ${quota-no} == yes ]] && print test; }
hostname() { print desktop; }
nix() {
  case "$*" in
    ('flake check --no-build --no-update-lock-file')
      print check >>"$trace"
      [[ ${check_ok-yes} == yes ]] ;;
    ('flake update')
      [[ ${no_refresh-no} != yes ]] || return 99
      if [[ ${quota-no} == yes && ${NIX_CONFIG-} != *'github.com=test'* ]]; then
        print -u2 'API rate limit exceeded'
        return 1
      fi ;;
    ('flake update helium') print targeted >>"$trace" ;;
    (*) print -u2 -r -- "Unexpected nix command: $*"; return 99 ;;
  esac
}
_update_eval_cmd=(mock_eval)
mock_eval() { print -rl -- /nix/store/target-system.drv hit; }
nix-store() {
  [[ $* == '-q --outputs /nix/store/target-system.drv' ]] || return 99
  print /nix/store/target-system
}
readlink() {
  [[ $* == '-f -- /run/current-system' || $* == '-f -- /nix/var/nix/profiles/system' ]] || return 99
  cat "$active"
}
_update_retry() {
  case "$*" in
    ('jj git fetch') print fetch >>"$trace"; print new >"$remote" ;;
    ("nix build --out-link $scratch/state/nixos-setup/build-$host /nix/store/target-system.drv^*")
      [[ ${build_ok-yes} == yes ]] ;;
    ('jj git push') print -r -- "push prompt=${GIT_TERMINAL_PROMPT-unset} askpass=${GIT_ASKPASS-unset}" >>"$trace"
      [[ ${push_ok-yes} == yes ]] ;;
    (*) return 99 ;;
  esac
}
activate() {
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

prelude=$'fetch\nsudo -v'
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
    query) "${_update_report_cmd[@]}" "$@" ;;
    generation) print 33 ;;
    preview) return 0 ;;
    record) return 1 ;; # Reporting failures must never alter update's result.
  esac
}

conflicted=yes
check_update 'conflicts stop update before asking for sudo' 1 ''
conflicted=no
sudo_ok=no
check_update 'failed sudo authorization stops before building or publishing' 1 "$prelude"
sudo_ok=yes

update --preview
grep -q '^preview /nix/store/target-system.drv$' "$scratch/reports"
: >"$scratch/reports"
check_update 'failed activation exits nonzero' 1 "$prelude"$'\nswitch'
if grep -q '^preview ' "$scratch/reports"; then exit 1; fi
if grep -q '^record ' "$scratch/reports"; then exit 1; fi
check_keepalive_stopped 'sudo keepalive stops when update fails'
can_switch=yes
check_update 'retry still switches an inactive target after the fetch was recorded' 0 "$prelude"$'\nswitch'
grep -q '^record /nix/store/old-system /nix/store/target-system 33 .*unchanged' "$scratch/reports"
: >"$scratch/reports"
check_update 'unchanged active system needs no credentials' 0 fetch
[[ ! -s "$scratch/reports" ]]
grep -q 'up to date' "$scratch/log"
print /nix/store/old-system >"$active"
can_switch=no moves_link_on_failure=yes
check_update 'activation can fail after moving the active system link' 1 "$prelude"$'\nswitch'
can_switch=yes moves_link_on_failure=no
check_update 'retry switches even if the failed activation already moved the link' 0 "$prelude"$'\nswitch'
check_update 'successful retry clears the pending activation' 0 fetch
quota=yes
check_update 'only a quota failure requests the per-host token' 0 $'fetch\npass show nix/github-token'
quota=no

print /nix/store/old-system >"$active"
dirty=yes
check_ok=no
check_update 'another host failing evaluation blocks authorization, activation and publication' 1 $'fetch\ncheck'
check_ok=yes
publication_ok=no
check_update 'unpublished edits cannot hide a broken lock-only change' 1 $'fetch\ncheck'
publication_ok=yes
prelude=$'fetch\ncheck\nsudo -v\ngh auth token --hostname github.com'
gh_ok=no
check_update 'missing gh login warns but does not stop the update' 0 "$prelude"$'\nswitch\ncommit\nbookmark\npush prompt=0 askpass='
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

: >"$trace"
switch
[[ ! -s $trace ]]
print /nix/store/old-system >"$active"
if build_ok=no switch; then exit 1; fi
[[ ! -s $trace && ! -e $scratch/state/nixos-setup/update-desktop.pending ]]
switch
[[ $(<"$trace") == switch ]]
print 'PASS: local switch skips unchanged systems and only activates successful builds'

dirty=no push_ok=yes
print '{"root":"root","nodes":{"root":{"inputs":{"helium":"helium"}}}}' >"$_update_repo/flake.lock"
update helium >"$scratch/log" 2>&1
grep -q '^targeted$' "$trace"
mkdir -p "$XDG_CACHE_HOME/nixos-setup"
: >"$XDG_CACHE_HOME/nixos-setup/candidate-desktop.json"
_update_candidate_cmd=(mock_candidate)
mock_candidate() {
  print -r -- "$1" >>"$scratch/attempts"
  print /nix/store/target-system
  if [[ $1 == reuse ]]; then print "$EPOCHSECONDS"; fi
}
zmodload zsh/datetime
no_refresh=yes
check_update 'fresh candidate skips input resolution and authorization' 0 fetch
[[ $(<"$scratch/attempts") == reuse ]]
dirty=yes
check_update 'a checked candidate needs no second evaluation' 0 $'fetch\nsudo -v\ngh auth token --hostname github.com\nswitch\ncommit\nbookmark\npush prompt=0 askpass='
dirty=no
: >"$scratch/attempts"
no_refresh=no
update --fresh >"$scratch/log" 2>&1
[[ $(<"$scratch/attempts") == match ]]
XDG_STATE_HOME=$scratch/state update --timings >"$scratch/timings"
grep -q 'reuse=verified' "$scratch/timings"
print 'PASS: targeted update, force refresh and timing history'

# Use a real Git tree for the freshness check, retaining the fetch, Nix and
# activation stubs. The receipt must be invalidated by changes during sync.
_update_candidate_cmd=("${real_candidate[@]}")
unfunction hostname
repo="${0:A:h:h:h}"
mv "$_update_repo" "$HOME/stubs"
git clone --quiet --shared "$repo" "$_update_repo"
receipt="$XDG_CACHE_HOME/nixos-setup/resolved-$(command hostname).json"
rm -f "$XDG_CACHE_HOME/nixos-setup/candidate-desktop.json"
check_update 'successful full refresh primes the local cache' 0 fetch
[[ -s $receipt ]]
no_refresh=yes
check_update 'recent full update only fetches and checks the local system' 0 fetch
grep -q 'recently refreshed' "$scratch/log"
if update --fresh >"$scratch/log" 2>&1; then exit 1; fi
no_refresh=no
rm "$receipt"
update helium >"$scratch/log" 2>&1
[[ ! -e $receipt ]]
print /nix/store/old-system >"$active"
can_switch=no
check_update 'failed activation does not prime freshness' 1 $'fetch\nsudo -v\nswitch'
[[ ! -e $receipt ]]
can_switch=yes
check_update 'successful activation primes freshness' 0 $'fetch\nsudo -v\nswitch'
no_refresh=yes
check_update 'successful retry allows reuse without a prompt' 0 fetch
touch "$XDG_STATE_HOME/nixos-setup/update-$(hostname).pending"
check_update 'recent receipt cannot skip a pending switch' 0 $'fetch\nsudo -v\nswitch'
print '# change' >>"$_update_repo/flake.nix"
check_update 'a changed checkout rejects the receipt' 1 fetch
