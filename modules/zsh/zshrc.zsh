# Interactive-only setup. The guard keeps the interactive parts out of
# non-interactive zsh (sourcing this file must not run fastfetch or touch the
# GPG agent).
if [[ -o interactive ]]; then
  # Leave package counts and version probes to an explicit fastfetch.
  fastfetch --structure-disabled packages --detect-version false

  # Set GPG_TTY before refreshing the agent: Home Manager exports it later in
  # .zshrc, and services.gpg-agent only refreshes the startup TTY when SSH
  # support is enabled.
  if [[ -n $TTY && -c $TTY ]]; then
    export GPG_TTY=$TTY
    gpg-connect-agent updatestartuptty /bye >/dev/null 2>&1
  fi

  # Fish-style history substring search on Up/Down is wired by
  # programs.zsh.historySubstringSearch in zsh.nix.

  # Fish-like word navigation and line editing.
  bindkey '^[[1;5C' forward-word
  bindkey '^[[1;5D' backward-word
  bindkey '^[[1;3C' forward-word
  bindkey '^[[1;3D' backward-word
  bindkey '^[[H' beginning-of-line
  bindkey '^[[F' end-of-line
  bindkey '^[OH' beginning-of-line
  bindkey '^[OF' end-of-line
  bindkey '^U' kill-whole-line

  # Starship owns PROMPT/RPROMPT (see modules/zsh/zsh.nix).

  # Case-insensitive completion, so `nix` offers `Nixos-Setup` after Tab.
  # This does not affect the grey inline preview: zsh-autosuggestions fetches
  # completions with an empty matcher-list and discards suggestions that do
  # not literally extend the typed prefix, so ghost text still needs the
  # exact case while Tab completion does not.
  zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
  # `cd` into a directory even when its name is also an exact match.
  zstyle ':completion:*' accept-exact-dirs true

  # Fish's completion pager behavior.
  zstyle ':completion:*' menu select
fi

# OpenCode wrappers: keep TERM for TUI compatibility. `env` execs the
# binary from PATH, so the opencode wrapper cannot recurse into itself.
opencode() {
  env TERM=xterm-256color opencode "$@"
}

oc() {
  opencode "$@"
}

# https://yazi-rs.github.io/docs/quick-start/#shell-wrapper
function y() {
	local tmp cwd; tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
	command yazi "$@" --cwd-file="$tmp"
	IFS= read -r -d '' cwd < "$tmp"
	[ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd" || builtin true
	command rm -f -- "$tmp"
}

# Network failures worth retrying: a brief Wi-Fi link drop takes DNS and
# connections down for a moment, and aborting the whole update over that is
# noise. Git over HTTPS reports these through curl ("Could not resolve host",
# "Operation timed out", a 50x from the forge, a broken TLS handshake or HTTP/2
# stream); ssh and Nix use the older wording. Anything else (authentication,
# 403, missing repository, conflicts) returns at once. Reads the captured output
# on stdin.
_update_is_transient() {
  grep -qiE 'could not resolve host|temporary failure in name resolution|network is unreachable|connection timed out|operation timed out|connection reset by peer|failed to connect|returned error: 50[234]|gnutls_handshake\(\) failed|ssl_error_syscall|rpc failed; curl (18|56|92)'
}

# Run one attempt with a pseudo-terminal, copying the session into the log for
# the transient check. A pty matters: nix, jj and git switch to plain
# non-interactive output (no colour, no live progress) as soon as stdout or
# stderr is a pipe, which is what `tee` and command substitution both do.
# `script` also forwards terminal input to the child, so sudo can prompt.
_update_run() {
  local log="$1"
  shift
  local -a cmd=("$@")
  script -qec "${(j: :)${(@q)cmd}}" "$log"
}

# Retry a network-backed step a few times when it fails for a clearly transient
# reason; the output stays live and the log is only read after a failure.
_update_retry() {
  local attempt=1 max_attempts=4 log rc
  log="$(mktemp "${TMPDIR:-/tmp}/update-retry.XXXXXX")" || return 1
  while true; do
    # Only allow source fallback after repeated cache failures.
    if [[ $1 == "$_update_builder" && $2 == build ]] && (( attempt == max_attempts )); then
      _update_run "$log" "$@" --fallback
    else
      _update_run "$log" "$@"
    fi
    rc=$?
    if (( rc == 0 )); then
      rm -f -- "$log"
      return 0
    fi
    if (( attempt >= max_attempts )) || ! _update_is_transient <"$log"; then
      rm -f -- "$log"
      return "$rc"
    fi
    echo "Transient network error; retrying ($attempt/$max_attempts)..." >&2
    sleep 5
    (( attempt++ ))
  done
}

# Keep the sudo timestamp from update's pre-build `sudo -v` fresh, so a long
# rebuild never brings back a prompt after the user has walked
# away. Usage: _update_sudo_keepalive PARENT_PID [INTERVAL_SECONDS]
# update's EXIT trap stops this loop on a normal return, but zsh does not run
# that trap when Ctrl-C kills the subshell; the parent check is what guarantees
# sudo is not kept unlocked once update is gone. A failed non-interactive
# refresh (timestamp revoked with `sudo -k`) also ends it.
_update_sudo_keepalive() {
  local parent="$1" interval="${2:-60}"
  while sleep "$interval"; do
    kill -0 "$parent" 2>/dev/null || return 0
    sudo -n -v 2>/dev/null || return 1
  done
}

# Resolve before update changes directory. Home Manager overrides with store paths.
typeset -ga _update_report_cmd=(python3 "${${(%):-%x}:A:h}/update_report.py")
typeset -ga _update_candidate_cmd=(python3 "${${(%):-%x}:A:h}/candidate.py")
typeset -ga _update_eval_cmd=(python3 "${${(%):-%x}:A:h}/evaluate.py")
typeset -g _update_builder=nix
_update_report() {
  "${_update_report_cmd[@]}" "$@"
}

_update_step() {
  local -F 3 elapsed=$(( SECONDS - stage_start ))
  timings+=("$1=${elapsed}s")
  local line="✓ $1  ·  ${elapsed}s"
  if [[ -t 1 && -z ${NO_COLOR+x} && ${TERM-} != dumb ]]; then
    print -r -- $'\e[32m'"$line"$'\e[0m'
  else
    print -r -- "$line"
  fi
  (( stage_start = SECONDS )) || :
}

# Called from update's EXIT trap: even a failed commit or push follows a real
# switch. Never retry or alter the exit status on account of the report.
_update_finish() {
  local result=$1
  if [[ -n $keepalive_pid ]]; then
    kill "$keepalive_pid" 2>/dev/null || :
  fi
  if [[ -n $switched_system ]]; then
    _update_report record "$active_system" "$switched_system" "$before_gen" \
      "${SECONDS%%.*}" "$publication" || print -u2 -r -- "Activated · $publication · report unavailable"
    _update_step Report
  fi
  if [[ $mode != preview ]]; then
    local log="$state_dir/timings.tsv"
    local outcome=ok
    (( result == 0 )) || outcome="failed:$stage"
    print -r -- "$EPOCHSECONDS"$'\t'"$mode"$'\t'"$outcome"$'\t'"$SECONDS"$'\t'"$reuse"$'\t'"${(j: | :)timings}" >>"$log" || :
    if [[ -s $log && $(wc -l <"$log") -gt 100 ]]; then
      tail -100 "$log" >"$log.tmp" && mv -f -- "$log.tmp" "$log"
    fi
  fi
  if (( result != 0 )); then
    print -u2 -r -- "✗ $stage failed · ${SECONDS}s"
  fi
  return 0
}

# Only a real switch needs sudo. Keep all interaction before the long build.
_update_authorize() {
  stage=Authorization
  sudo -v || return 1
  # Expand the parent PID before forking the keepalive.
  local update_pid=$sysparams[pid]
  _update_sudo_keepalive "$update_pid" &
  keepalive_pid=$!
  if (( lock_changed )) && ! gh auth token --hostname github.com >/dev/null 2>&1; then
    echo "gh is not logged in to github.com: the final push will fail. Run: gh auth login --hostname github.com --git-protocol https --web" >&2
  fi
  _update_step "$stage"
}

# Public inputs normally need no authentication. Retry a shared-IP quota
# failure with the per-host token, scoped to that one Nix invocation.
_update_inputs() {
  local github_token nix_config_extra
  update_log="$(nix flake update "$@" 2>&1)"
  update_status=$?
  if (( update_status != 0 )) && [[ $update_log == *'API rate limit exceeded'* ]] &&
      github_token="$(pass show nix/github-token 2>/dev/null)"; then
    github_token="${github_token%%$'\n'*}"
    github_token="${github_token//$'\r'/}"
    nix_config_extra="access-tokens = github.com=${github_token}"
    update_log="$(NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}${nix_config_extra}" nix flake update "$@" 2>&1)"
    update_status=$?
  fi
}

# Keep the derivation as the single source for preview, build and activation.
_apply_host() {
  local target_drv target_system pending profile
  stage='System evaluation'
  if [[ -n $prepared ]]; then
    target_system=$prepared
    print -r -- "│  Reusing checked candidate · $reuse"
  else
    local evaluation
    evaluation="$("${_update_eval_cmd[@]}")" || return $?
    target_drv="${evaluation%%$'\n'*}"
    timings+=("eval=${evaluation##*$'\n'}")
    if [[ $mode == preview ]]; then
      _update_report preview "$target_drv"
      return $?
    fi
    target_system="$(nix-store -q --outputs "$target_drv")" || return $?
    [[ ! -d $target_system || $reuse == recent ]] || reuse=store
  fi
  active_system="$(readlink -f -- /run/current-system)" || return $?
  profile="$(readlink -f -- /nix/var/nix/profiles/system)" || return $?
  pending="$state_dir/update-${host}.pending"
  _update_step "$stage · $host"
  if [[ $lock_changed == 0 && $target_system == "$active_system" &&
        $profile == "$target_system" && ! -e $pending ]]; then
    print -r -- "└─ System is up to date · ${SECONDS}s"
    return 0
  fi

  if [[ $mode == update ]]; then
    _update_authorize || return $?
  fi
  stage=Build
  local root="$state_dir/build-$host"
  if [[ -z $prepared ]]; then
    _update_retry "$_update_builder" build --out-link "$root" "${target_drv}^*" || return $?
  fi
  _update_step "$stage"
  stage=Activation
  before_gen=$(_update_report generation "$active_system") || before_gen='?'
  # Activation can move /run/current-system even on failure. Keep the marker
  # until both the command and the active path confirm success.
  : >"$pending" || return $?
  sudo -- nixos-rebuild switch --store-path "$target_system" || return $?
  switched_system="$(readlink -f -- /run/current-system)" || return $?
  if [[ $switched_system != "$target_system" ]]; then
    print -u2 'Active system differs from the requested build.'
    switched_system=''
    return 1
  fi
  if (( lock_changed )); then publication='not committed'; fi
  _update_step "$stage"
  stage='Clearing pending marker'
  rm -f -- "$pending" "$root"
}

switch() {
  (( $# == 0 )) || { print -u2 'Usage: switch'; return 2; }
  _update_main switch
}

update() {
  case "$#:${1-}" in
    0:) _update_main update ;;
    1:--fresh) _update_main update --fresh ;;
    1:--preview) _update_main preview ;;
    1:--prepare) systemctl --user start --no-block nixos-prepare.service ;;
    1:[a-zA-Z]*)
      if [[ -f $HOME/Nixos-Setup/flake.lock ]] &&
          (cd "$HOME/Nixos-Setup" && "${_update_candidate_cmd[@]}" input "$1"); then
        _update_main update "$1"
      else
        print -u2 "Unknown flake input: $1"
        return 2
      fi ;;
    *) _update_report query "$@" ;;
  esac
}

_update_main() (
  local mode=$1
  # Keep the caller's directory/stack unchanged on every exit path. Interactive
  # shells do not use errexit, so each fallible step must be checked explicitly.
  cd -- "$HOME/Nixos-Setup" || return 1

  local state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nixos-setup"
  local host lock_fd prepared='' reuse=miss
  local -a timings=() inputs=()
  [[ -z ${2-} || $2 == --fresh ]] || inputs=("$2")
  host="$(hostname)" || return $?
  local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/nixos-setup"
  local manifest="$cache_dir/candidate-${host}.json"
  zmodload zsh/system zsh/datetime || return $?
  mkdir -p -- "$state_dir" || return $?
  : >>"$state_dir/update.lock" || return $?
  zsystem flock -t 0 -f lock_fd "$state_dir/update.lock" || {
    print -u2 "Another switch or update is running."
    return 1
  }
  local remote_bookmark="master@origin"
  local active_system update_log changes commit_msg
  local conflicts lock_diff lock_changed=0
  local update_status=0 keepalive_pid probe_fd recent_rev expires_at resolved_at input_hashes
  local -F 3 SECONDS=0
  local -F 9 stage_start=0
  local stage=Preflight switched_system='' before_gen='?' publication='lock unchanged'
  trap '_update_finish $?' EXIT

  conflicts="$(jj log -r '::@ & conflicts()' --no-graph -T 'commit_id ++ "\n"')" || return $?
  if [[ -n "$conflicts" ]]; then
    echo "Unresolved Jujutsu conflicts: update stopped before fetching." >&2
    echo "Inspect with: jj log -r '::@ & conflicts()'" >&2
    return 1
  fi

  if [[ $mode != update ]]; then
    publication='local switch'
    _apply_host
    return $?
  fi

  # Overlap the read-only probe with the public fetch. Never rebase or
  # modify flake.lock in parallel with another workspace writer.
  if [[ -z ${2-} && -f "$cache_dir/resolved-${host}.json" ]]; then
    exec {probe_fd}< <("${_update_candidate_cmd[@]}" recent)
  fi
  _update_step Preflight
  stage='Repository sync'
  echo "│  Fetching changes via Jujutsu..."
  _update_retry jj git fetch || return 1

  # Rebase the working copy onto the remote main branch to avoid divergence.
  echo "│  Rebasing onto $remote_bookmark..."
  jj rebase -d "$remote_bookmark" || return $?

  # A successful jj rebase may still introduce conflicts, including in parents
  # of the empty working-copy commit. Do not feed conflict markers to Nix.
  conflicts="$(jj log -r '::@ & conflicts()' --no-graph -T 'commit_id ++ "\n"')" || return $?
  if [[ -n "$conflicts" ]]; then
    echo "Rebase left unresolved Jujutsu conflicts: no flake update, push or rebuild performed." >&2
    echo "Inspect with: jj log -r '::@ & conflicts()'" >&2
    return 1
  fi

  _update_step "$stage"
  stage='Flake update'
  if [[ -n $probe_fd ]]; then
    read -r recent_rev expires_at <&$probe_fd || recent_rev=''
    exec {probe_fd}<&-
  fi
  if [[ -n $recent_rev && $expires_at == <-> ]] && (( EPOCHSECONDS < expires_at )) &&
      [[ $(git rev-parse HEAD) == "$recent_rev" ]] && git diff --quiet "$recent_rev" --; then
    reuse=recent
    print '│  Inputs recently refreshed; checking the local system.'
  elif [[ -z ${2-} && -f $manifest ]] && prepared="$("${_update_candidate_cmd[@]}" reuse)"; then
    reuse=candidate
    resolved_at="${prepared#*$'\n'}"
    prepared="${prepared%%$'\n'*}"
  else
    echo "│  Updating flake inputs..."
    resolved_at=$EPOCHSECONDS
    _update_inputs "${inputs[@]}"
    if [[ $update_status == 0 && -f $manifest ]] && prepared="$("${_update_candidate_cmd[@]}" match)"; then
      reuse=verified
    fi
  fi

  if [[ "$update_status" -ne 0 ]]; then
    printf '%s\n' "$update_log"
    if printf '%s\n' "$update_log" | grep -q 'API rate limit exceeded'; then
      echo "GitHub's API quota is exhausted. Store a token once per Host:" >&2
      echo "  pass insert -m nix/github-token   # classic PAT, no scopes" >&2
      echo "Then rerun update. See docs/runbooks/security-rotation.md." >&2
    fi
    echo "nix flake update failed: no commit, push or rebuild performed." >&2
    return 1
  fi
  # Keep warnings visible, but fold the verbose revision list into the report.
  printf '%s\n' "$update_log" | grep -vE "^([•·] (Updated|Added|Removed) input |  (→ |')|warning: updating lock file )" || :
  _update_step "$stage"
  stage='System evaluation'
  if (( ! ${#inputs} )) && [[ $resolved_at == <-> && -f flake.nix ]]; then
    input_hashes="$(git hash-object flake.nix flake.lock)" || input_hashes=''
  fi

  # Check if flake.lock has been modified in Jujutsu.
  lock_diff="$(jj diff -- flake.lock)" || return $?
  if [[ -n "$lock_diff" ]]; then
    # The lockfile is committed and pushed only after this host switched
    # successfully with it.
    lock_changed=1
    # Prepared builds already passed the all-host check for this tree and lock.
    if [[ -z $prepared ]]; then
      stage='All-host check'
      nix flake check --no-build --no-update-lock-file || return $?
      "${_update_candidate_cmd[@]}" check-publication || return $?
      _update_step "$stage"
    fi
  fi

  _apply_host || return $?

  if [[ "$lock_changed" -eq 1 ]]; then
    if [[ $(jj diff -- flake.lock) != "$lock_diff" ]]; then
      print -u2 'flake.lock changed during activation; leaving it unpublished.'
      return 1
    fi
    stage='Commit'
    publication='commit failed, not pushed'
    # Extract the "Updated input" lines and their surrounding version lines.
    changes="$(printf '%s\n' "$update_log" | grep -A 2 'Updated input' | grep -v '^--$' | tr '\n' ' ')"
    changes="${changes% }"
    if [[ -z "$changes" ]]; then
      changes="flake.lock was updated"
    fi

    commit_msg="chore(flake): update flake.lock $changes"

    jj commit -m "$commit_msg" flake.lock || return $?

    # Move the master bookmark to the commit just created (@-).
    stage='Bookmark move'
    publication='committed, bookmark move failed'
    jj bookmark move master --to @- || return $?

    # No prompt may appear this late: with bad credentials git fails at once
    # instead of waiting for a username, and the commit stays local for a later
    # `jj git push`. GIT_TERMINAL_PROMPT=0 only covers the terminal; git asks
    # GIT_ASKPASS, core.askPass and SSH_ASKPASS (a desktop dialog) first, and a
    # set-but-empty GIT_ASKPASS stops that chain.
    stage='Push'
    publication='committed, push failed'
    echo "│  Pushing changes to remote..."
    GIT_TERMINAL_PROMPT=0 GIT_ASKPASS= _update_retry jj git push || return 1
    publication='committed & pushed'
    _update_step 'Commit & push'
  fi

  # Only successful full updates can refresh this receipt. Preserve the
  # original resolution time even when activation or publication took a while.
  if [[ -n $input_hashes ]]; then
    "${_update_candidate_cmd[@]}" remember "$resolved_at" "$input_hashes" ||
      print -u2 'Update succeeded; could not save input freshness.'
  fi
  return 0
)
