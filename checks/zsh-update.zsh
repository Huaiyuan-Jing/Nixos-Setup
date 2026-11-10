#!/usr/bin/env zsh
# Exercise update's failure boundaries without fetching, pushing or rebuilding.
# Usage: zsh -f checks/zsh-update.zsh modules/zsh/zshrc.zsh
emulate -L zsh
setopt NO_UNSET PIPE_FAIL

source "${1:A}"
work=$(mktemp -d "${TMPDIR:-/tmp/opencode}/zsh-update.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
export HOME="$work/home"
mkdir -p "$HOME/Nixos-Setup" "$work/caller directory"
cd "$work/caller directory"
start_pwd=$PWD
start_stack="${(j: :)dirstack}"
failures=0

# Only external commands are stubbed. The real update function runs without
# errexit, just as it does in an interactive shell. Marker files survive the
# command substitutions and subshell used by update.
event() {
  print -r -- "$1" >> "$work/events"
  if [[ "$scenario" == "$1-failure" ]]; then
    print -u2 -r -- "injected $1 failure"
    return 17
  fi
}

jj() {
  case "$1 $2" in
    'log -r')
      if [[ "$3" == *'conflicts()'* ]]; then
        local stage=preflight
        [[ -f "$work/rebased" ]] && stage=conflicts
        event "$stage" || return $?
        if [[ "$scenario:$stage" == existing-conflict:preflight ||
              "$scenario:$stage" == rebase-conflict:conflicts ]]; then
          print -r -- conflicted-commit
        fi
      else
        local stage=remote-before
        [[ -f "$work/fetched" ]] && stage=remote-after
        event "$stage" || return $?
        if [[ "$stage" == remote-after && "$scenario" != unchanged ]]; then
          print -r -- new-remote
        else
          print -r -- old-remote
        fi
      fi
      ;;
    'git fetch')
      event fetch || return $?
      touch "$work/fetched"
      ;;
    'rebase -d')
      event rebase || return $?
      touch "$work/rebased"
      ;;
    'diff --')
      event diff || return $?
      if [[ "$scenario" != unchanged && "$scenario" != remote-only ]]; then
        print -r -- 'Modified flake.lock'
      fi
      ;;
    'commit -m') event commit ;;
    'bookmark move'|'bookmark set') event bookmark ;;
    'git push') event push ;;
    *) print -u2 -r -- "unexpected jj invocation: $*"; return 99 ;;
  esac
}

nix() {
  case "$1 $2" in
    'flake update')
      event update || return $?
      print -r -- 'Updated input llm-agents'
      ;;
    'flake check')
      [[ $# == 3 && "$3" == --no-build ]] || return 99
      event check
      ;;
    *) print -u2 -r -- "unexpected nix invocation: $*"; return 99 ;;
  esac
}

hostname() { print -r -- desktop; }
sudo() {
  [[ $# == 4 && "$*" == 'nixos-rebuild switch --flake .#desktop' ]] || return 99
  event rebuild
}

test_case() {
  local scenario=$1 expect_success=$2 expected_events=$3 expected_check=$4 result actual saw_check
  rm -f -- "$work/fetched" "$work/rebased"
  : > "$work/events"
  check_log=caller-value
  update > "$work/output" 2>&1
  result=$?
  # The background check races the foreground rebuild, so its position is not
  # pinned: compare the ordered foreground stages without it and assert its
  # presence separately ("maybe" covers a check killed by a failed rebuild).
  actual="$(grep -v '^check$' "$work/events" | tr '\n' ' ')"
  actual="${actual% }"
  saw_check=no
  grep -qx check "$work/events" && saw_check=yes
  if (( (result == 0) != expect_success )) ||
     [[ "$actual" != "$expected_events" || "$PWD" != "$start_pwd" ||
        "${(j: :)dirstack}" != "$start_stack" || "$check_log" != caller-value ]] ||
     [[ "$expected_check" != maybe && "$saw_check" != "$expected_check" ]]; then
    print -u2 -r -- "FAIL $scenario: status=$result, stages=$actual, check=$saw_check, cwd=$PWD"
    cat "$work/output" >&2
    (( failures += 1 ))
    # Restore the fixture after a failing implementation changed the caller.
    cd "$start_pwd"
    dirstack=()
  else
    print -r -- "PASS $scenario"
  fi
}

test_case existing-conflict 0 'preflight' no
test_case preflight-failure 0 'preflight' no
test_case remote-before-failure 0 'preflight remote-before' no
test_case fetch-failure 0 'preflight remote-before fetch' no
test_case remote-after-failure 0 'preflight remote-before fetch remote-after' no
test_case rebase-failure 0 'preflight remote-before fetch remote-after rebase' no
# jj rebase can return success while introducing a conflict in an ancestor.
test_case rebase-conflict 0 'preflight remote-before fetch remote-after rebase conflicts' no
test_case conflicts-failure 0 'preflight remote-before fetch remote-after rebase conflicts' no
test_case update-failure 0 'preflight remote-before fetch remote-after rebase conflicts update' no
test_case diff-failure 0 'preflight remote-before fetch remote-after rebase conflicts update diff' no
test_case check-failure 0 'preflight remote-before fetch remote-after rebase conflicts update diff rebuild' yes
test_case commit-failure 0 'preflight remote-before fetch remote-after rebase conflicts update diff rebuild commit' yes
test_case bookmark-failure 0 'preflight remote-before fetch remote-after rebase conflicts update diff rebuild commit bookmark' yes
test_case push-failure 0 'preflight remote-before fetch remote-after rebase conflicts update diff rebuild commit bookmark push' yes
test_case rebuild-failure 0 'preflight remote-before fetch remote-after rebase conflicts update diff rebuild' maybe
test_case unchanged 1 'preflight remote-before fetch remote-after rebase conflicts update diff' no
test_case remote-only 1 'preflight remote-before fetch remote-after rebase conflicts update diff rebuild' no
test_case success 1 'preflight remote-before fetch remote-after rebase conflicts update diff rebuild commit bookmark push' yes

(( failures == 0 )) || exit 1

# Use real Jujutsu to prove that a successful rebase can leave a conflicted
# ancestor even after the user has resolved the working-copy file.
fixture_jj() {
  command jj --config 'user.name="Update check"' --config 'user.email="check@example.invalid"' "$@" \
    >> "$work/jj-output" 2>&1 || {
      cat "$work/jj-output" >&2
      exit 1
    }
}
cd "$HOME/Nixos-Setup"
fixture_jj git init --colocate
print -r -- '{"revision":"base"}' > flake.lock
fixture_jj commit -m base
fixture_jj bookmark create base -r @-
print -r -- '{"revision":"local"}' > flake.lock
fixture_jj commit -m local
fixture_jj bookmark create local -r @-
fixture_jj new base
print -r -- '{"revision":"remote"}' > flake.lock
fixture_jj commit -m remote
fixture_jj rebase -r local -d @-
fixture_jj new local
print -r -- '{"revision":"remote"}' > flake.lock

# Allow only read-only queries during update: a broken guard must never run
# real fetch/push commands, even in this disposable repository.
jj() {
  [[ "$1" == log ]] || { event unexpected-jj-command; return 99; }
  command jj "$@"
}
[[ -z "$(jj log -r '@ & conflicts()' --no-graph -T commit_id)" &&
   -n "$(jj log -r '@- & conflicts()' --no-graph -T commit_id)" ]] || exit 1
: > "$work/events"
scenario=ancestral-conflict
if update > "$work/output" 2>&1; then
  print -u2 'FAIL ancestral-conflict: update succeeded'
  exit 1
fi
[[ ! -s "$work/events" && "$(<"$work/output")" == *'Unresolved Jujutsu conflicts'* ]] || {
  cat "$work/output" >&2
  exit 1
}
print -r -- 'PASS ancestral-conflict (real jj rebase)'
