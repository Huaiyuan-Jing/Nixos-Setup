# Interactive-only setup. The guard lets checks source this file in a
# non-interactive zsh to verify the exported functions without running
# fastfetch or touching the GPG agent.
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

# opencode2 wrappers: keep TERM for TUI compatibility. `env` execs the
# binary from PATH, so the opencode2 wrapper cannot recurse into itself.
opencode2() {
  env TERM=xterm-256color opencode2 "$@"
}

opencode() {
  opencode2 "$@"
}

oc() {
  opencode2 "$@"
}

# https://yazi-rs.github.io/docs/quick-start/#shell-wrapper
function y() {
	local tmp cwd; tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
	command yazi "$@" --cwd-file="$tmp"
	IFS= read -r -d '' cwd < "$tmp"
	[ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd" || builtin true
	command rm -f -- "$tmp"
}

# Update the flake via Jujutsu, commit flake.lock, push, and rebuild.
update() (
  # Keep the caller's directory/stack unchanged on every exit path. Interactive
  # shells do not use errexit, so each fallible step must be checked explicitly.
  cd -- "$HOME/Nixos-Setup" || return 1

  local remote_bookmark="master@origin"
  local remote_before remote_after remote_updated need_rebuild update_log changes commit_msg
  local conflicts lock_diff check_log

  conflicts="$(jj log -r '::@ & conflicts()' --no-graph -T 'commit_id ++ "\n"')" || return $?
  if [[ -n "$conflicts" ]]; then
    echo "Unresolved Jujutsu conflicts: update stopped before fetching." >&2
    echo "Inspect with: jj log -r '::@ & conflicts()'" >&2
    return 1
  fi

  echo "Pulling latest changes via Jujutsu..."
  remote_before="$(jj log -r "$remote_bookmark" --no-graph -T 'commit_id')" || return $?
  jj git fetch || return $?
  remote_after="$(jj log -r "$remote_bookmark" --no-graph -T 'commit_id')" || return $?

  remote_updated=0
  if [[ -n "$remote_after" && "$remote_before" != "$remote_after" ]]; then
    remote_updated=1
    echo "Remote $remote_bookmark has new commits."
  fi

  # Rebase the working copy onto the remote main branch to avoid divergence.
  echo "Rebasing onto $remote_bookmark..."
  jj rebase -d "$remote_bookmark" || return $?

  # A successful jj rebase may still introduce conflicts, including in parents
  # of the empty working-copy commit. Do not feed conflict markers to Nix.
  conflicts="$(jj log -r '::@ & conflicts()' --no-graph -T 'commit_id ++ "\n"')" || return $?
  if [[ -n "$conflicts" ]]; then
    echo "Rebase left unresolved Jujutsu conflicts: no flake update, push or rebuild performed." >&2
    echo "Inspect with: jj log -r '::@ & conflicts()'" >&2
    return 1
  fi

  need_rebuild=0

  echo "Updating nix flake..."
  if ! update_log="$(nix flake update 2>&1)"; then
    printf '%s\n' "$update_log"
    echo "nix flake update failed: no commit, push or rebuild performed." >&2
    return 1
  fi
  printf '%s\n' "$update_log"

  # Check if flake.lock has been modified in Jujutsu.
  lock_diff="$(jj diff -- flake.lock)" || return $?
  if [[ -n "$lock_diff" ]]; then
    # Gate the push: the flake checks must pass against the new lock before
    # it is committed, so a failing check never reaches the remote.
    echo "Running flake checks before committing flake.lock..."
    if ! check_log="$(nix flake check --no-build 2>&1)"; then
      printf '%s\n' "$check_log"
      echo "nix flake check failed: flake.lock left uncommitted and unpushed." >&2
      echo "Fix the failing check above, then re-run: update" >&2
      return 1
    fi
    echo "Flake checks passed. Generating commit message from update log..."

    # Extract the "Updated input" lines and their surrounding version lines.
    changes="$(printf '%s\n' "$update_log" | grep -A 2 'Updated input' | grep -v '^--$' | tr '\n' ' ')"
    changes="${changes% }"
    if [[ -z "$changes" ]]; then
      changes="flake.lock was updated"
    fi

    commit_msg="chore(flake): update flake.lock $changes"

    jj commit -m "$commit_msg" flake.lock || return $?

    # Move the master bookmark to the commit just created (@-).
    echo "Moving master bookmark to the new commit..."
    jj bookmark move master --to @- || return $?

    echo "Pushing changes to remote..."
    jj git push || return $?

    need_rebuild=1
  fi

  if [[ "$remote_updated" -eq 1 ]]; then
    need_rebuild=1
  fi

  if [[ "$need_rebuild" -eq 1 ]]; then
    echo "Rebuilding and switching NixOS configuration..."
    sudo nixos-rebuild switch --flake ".#$(hostname)" || return $?
  else
    echo "No remote updates and flake.lock unchanged. No system rebuild needed."
  fi

)
