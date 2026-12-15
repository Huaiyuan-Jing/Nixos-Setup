# Interactive-only setup. The guard keeps the interactive parts out of
# non-interactive zsh (sourcing this file must not run fastfetch or touch the
# GPG agent).
if [[ -o interactive ]]; then
  fastfetch

  # Set GPG_TTY before refreshing the agent: Home Manager exports it later in
  # .zshrc, and services.gpg-agent only refreshes the startup TTY when SSH
  # support is enabled.
  export GPG_TTY="$(tty)"
  gpg-connect-agent updatestartuptty /bye >/dev/null 2>&1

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

# The same, as root. sudo runs in the caller's terminal and `script` inside it:
# sudo's timestamp is tty-scoped, so update's opening `sudo -v` only covers a
# sudo started on this terminal, never one inside the fresh pty that `script`
# opens. The log must not sit directly in a sticky world-writable directory
# such as /tmp, where fs.protected_regular forbids root from opening a file
# another user owns; callers pass a path inside a private directory.
_update_run_root() {
  local log="$1"
  shift
  local -a cmd=("$@")
  sudo -- script -qec "${(j: :)${(@q)cmd}}" "$log"
}

# Retry a network-backed step a few times when it fails for a clearly transient
# reason; the output stays live and the log is only read after a failure.
_update_retry() {
  local attempt=1 max_attempts=4 log rc
  log="$(mktemp "${TMPDIR:-/tmp}/update-retry.XXXXXX")" || return 1
  while true; do
    _update_run "$log" "$@"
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

# Keep the sudo timestamp from update's opening `sudo -v` fresh, so a slow
# fetch or a long rebuild never brings back a prompt after the user has walked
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

# Rebuild and switch this host with the same transient-network retry. `--fallback`
# is added on the last attempt only. Without it a substituter miss (a DNS blip
# that survived the retries) aborts the switch with "no substituter that can
# build it"; with it on every attempt, an unreachable cache would instead start
# compiling the whole system from source instead of failing fast and retrying.
_rebuild_host() {
  local flake="$1"
  local attempt=1 max_attempts=4 logdir log rc
  local -a flags

  # A private directory (mode 700, owned by the user) for the root-written log;
  # see _update_run_root.
  logdir="$(mktemp -d "${TMPDIR:-/tmp}/update-rebuild.XXXXXX")" || return 1
  log="$logdir/log"
  : >"$log" || { rm -rf -- "$logdir"; return 1; }
  while true; do
    flags=(switch --flake "$flake")
    (( attempt >= max_attempts )) && flags+=(--fallback)
    _update_run_root "$log" nixos-rebuild "${flags[@]}"
    rc=$?
    if (( rc == 0 )); then
      rm -rf -- "$logdir"
      return 0
    fi
    if (( attempt >= max_attempts )) || ! _update_is_transient <"$log"; then
      rm -rf -- "$logdir"
      return "$rc"
    fi
    echo "Transient network error; retrying ($attempt/$max_attempts)..." >&2
    sleep 5
    (( attempt++ ))
  done
}

# Resolve before update changes directory. Home Manager overrides with store paths.
typeset -ga _update_report_cmd=(python3 "${${(%):-%x}:A:h}/update_report.py")
_update_report() {
  "${_update_report_cmd[@]}" "$@"
}

_update_step() {
  local line="✓ $1  ·  $(( SECONDS - stage_start ))s"
  if [[ -t 1 && -z ${NO_COLOR+x} && ${TERM-} != dumb ]]; then
    print -r -- $'\e[32m'"$line"$'\e[0m'
  else
    print -r -- "$line"
  fi
  stage_start=$SECONDS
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
      "$SECONDS" "$publication" || print -u2 -r -- "Activated · $publication · report unavailable"
  fi
  if (( result != 0 )); then
    print -u2 -r -- "✗ $stage failed · ${SECONDS}s"
  fi
  return 0
}

# Update the flake via Jujutsu, rebuild this host, then commit and push flake.lock.
update() (
  if (( $# )); then
    _update_report query "$@"
    return $?
  fi
  # Keep the caller's directory/stack unchanged on every exit path. Interactive
  # shells do not use errexit, so each fallible step must be checked explicitly.
  cd -- "$HOME/Nixos-Setup" || return 1

  local remote_bookmark="master@origin"
  local host host_flake target_system target_drv active_system state_dir pending update_log changes commit_msg
  local conflicts lock_diff lock_changed
  local github_token nix_config_extra update_status update_pid keepalive_pid
  local -i SECONDS=0 stage_start=0
  local stage=Preflight switched_system='' before_gen='?' publication='lock unchanged'
  trap '_update_finish $?' EXIT

  conflicts="$(jj log -r '::@ & conflicts()' --no-graph -T 'commit_id ++ "\n"')" || return $?
  if [[ -n "$conflicts" ]]; then
    echo "Unresolved Jujutsu conflicts: update stopped before fetching." >&2
    echo "Inspect with: jj log -r '::@ & conflicts()'" >&2
    return 1
  fi

  # Everything that can need a person happens here, before the first network
  # step: the sudo touch/password, a pinentry for pass, a keyring unlock for gh.
  # After this block update runs unattended to the end.
  echo "Authorizing sudo for this update..."
  if ! sudo -v; then
    echo "sudo authorization failed: update stopped before fetching." >&2
    return 1
  fi
  zmodload zsh/system || return $?
  # Read the pid before forking: zsh expands the arguments of `cmd … &` in the
  # child, where $sysparams[pid] would be the keepalive's own pid.
  update_pid=$sysparams[pid]
  _update_sudo_keepalive "$update_pid" &
  keepalive_pid=$!

  # `nix flake update` resolves every branch-tracking GitHub input through
  # api.github.com. Unauthenticated requests share this public IP's 60/hour
  # quota, which the campus NAT exhausts, so use the per-host token from pass
  # when it exists. NIX_CONFIG applies to that command only: the token is never
  # written outside the pass store.
  if github_token="$(pass show nix/github-token 2>/dev/null)"; then
    github_token="${github_token%%$'\n'*}"
    github_token="${github_token//$'\r'/}"
    nix_config_extra="access-tokens = github.com=${github_token}"
  else
    echo "No nix/github-token in pass: nix flake update uses the shared unauthenticated GitHub quota (60/hour)." >&2
  fi

  # The final push authenticates through gh's credential helper. Reading the
  # token now (local keyring, no network) surfaces a logged-out gh or a locked
  # keyring at the start instead of at the end.
  if ! gh auth token --hostname github.com >/dev/null 2>&1; then
    echo "gh is not logged in to github.com: the final push will fail. Run: gh auth login && gh auth setup-git" >&2
  fi

  _update_step 'Preflight & authorization'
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

  lock_changed=0

  _update_step "$stage"
  stage='Flake update'
  echo "│  Updating flake inputs..."
  if [[ -n "$nix_config_extra" ]]; then
    update_log="$(NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}${nix_config_extra}" nix flake update 2>&1)"
  else
    update_log="$(nix flake update 2>&1)"
  fi
  update_status=$?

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

  # Check if flake.lock has been modified in Jujutsu.
  lock_diff="$(jj diff -- flake.lock)" || return $?
  if [[ -n "$lock_diff" ]]; then
    # The lockfile is committed and pushed only after this host switched
    # successfully with it.
    lock_changed=1
  fi

  # Fetch and activation are independent. A previous fetch (even one made
  # outside update) says nothing about which generation is active on this Host.
  host="$(hostname)" || return $?
  host_flake=".#${host}"
  # Reuse this evaluation for the preview: re-evaluating the whole flake
  # can consume the entire dry-run timeout before it even queries a cache.
  echo "│  Evaluating $host..."
  target_system="$(nix eval --raw ".#nixosConfigurations.${host}.config.system.build.toplevel" \
    --apply 's: s.outPath + "\n" + s.drvPath')" || return $?
  target_drv="${target_system#*$'\n'}"
  target_system="${target_system%%$'\n'*}"
  active_system="$(readlink -f -- /run/current-system)" || return $?
  state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nixos-setup"
  pending="$state_dir/update-${host}.pending"
  _update_step "$stage · $host"
  if [[ "$lock_changed" -eq 1 || "$target_system" != "$active_system" || -e "$pending" ]]; then
    stage='Activation'
    before_gen=$(_update_report generation "$active_system") || before_gen='?'
    echo "│  Estimating downloads and builds..."
    _update_report preview "$target_drv" || echo '│  Estimate unknown'
    stage_start=$SECONDS
    # Activation can move /run/current-system and still exit unsuccessfully.
    # Record the attempt before invoking sudo; only success clears it.
    mkdir -p -- "$state_dir" || return $?
    : >"$pending" || return $?
    echo "│  Rebuilding and switching $host..."
    if ! _rebuild_host "$host_flake"; then
      echo "nixos-rebuild failed: flake.lock left uncommitted and unpushed." >&2
      return 1
    fi
    switched_system="$(readlink -f -- /run/current-system)" || switched_system=''
    [[ -n $switched_system ]] || print -u2 'Activated · cannot read active system for report'
    if (( lock_changed )); then publication='not committed'; fi
    _update_step "$stage"
    stage='Clearing pending marker'
    rm -f -- "$pending" || return $?
  else
    print -r -- "└─ System is up to date · ${SECONDS}s"
  fi

  if [[ "$lock_changed" -eq 1 ]]; then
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

)
