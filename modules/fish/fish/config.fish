if status is-interactive
    direnv hook fish | source
    # Commands to run in interactive sessions can go here
    # python3 ~/.config/fish/logo_gen.py
    fastfetch --logo NixOS2
    set -gx GPG_TTY (tty)
    gpg-connect-agent updatestartuptty /bye >/dev/null 2>&1
    abbr -a js jj status
    abbr -a jl jj log
    abbr -a jd jj diff
    abbr -a jn jj new
    abbr -a jsq jj squash
    abbr -a jg jj git
    abbr -a jgp jj git push
    abbr -a jgf jj git fetch
    abbr -a jund jj undo
    abbr -a bd bypy --downloader aria2c --downloader-arguments "'-x 2 -s 2 -k 20M --user-agent=\"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36\" --referer=\"https://pan.baidu.com/\" --file-allocation=none'" download
    abbr -a vpn ~/Nixos-Setup/scripts/vpn-up.sh
    abbr -a vpnd ~/Nixos-Setup/scripts/vpn-down.sh
end

# The nixpkgs `opencode` is uninstalled; opencode2 is the only CLI. Kitty's
# TERM=xterm-kitty trips its TUI, so force xterm-256color on every entry point.
# `env` execs the binary straight from PATH, so the `opencode2` wrapper cannot
# recurse into itself (a bare `command` would be handed to env as a program).
function opencode2 --wraps opencode2 --description "OpenCode 2 with TERM=xterm-256color"
    env TERM=xterm-256color opencode2 $argv
end

function opencode --wraps opencode2 --description "Alias for opencode2 (TERM=xterm-256color)"
    opencode2 $argv
end

function oc --wraps opencode2 --description "Alias for opencode2 (TERM=xterm-256color)"
    opencode2 $argv
end

function update --description "Update NixOS flake via jj, commit changes, push, and rebuild"
    pushd ~/Nixos-Setup/ || return 1

    echo "Pulling latest changes via Jujutsu..."
    set -l remote_bookmark "master@origin"
    set -l remote_before (jj log -r $remote_bookmark --no-graph -T 'commit_id' 2>/dev/null)
    jj git fetch
    set -l remote_after (jj log -r $remote_bookmark --no-graph -T 'commit_id' 2>/dev/null)

    set -l remote_updated 0
    if test -n "$remote_after"; and test "$remote_before" != "$remote_after"
        set remote_updated 1
        echo "Remote $remote_bookmark has new commits."
    end

    # 将当前工作副本变基到远程主分支，避免分叉
    if jj log -r $remote_bookmark --no-graph -T commit_id >/dev/null 2>&1
        echo "Rebasing onto $remote_bookmark..."
        jj rebase -d $remote_bookmark
    else
        echo "Remote bookmark $remote_bookmark not found, skipping rebase."
    end

    set -l need_rebuild 0

    echo "Updating nix flake..."
    set -l update_log (nix flake update 2>&1)
    printf '%s\n' $update_log

    # Check if flake.lock has been modified in Jujutsu
    if jj diff -- flake.lock | string length -q
        echo "flake.lock updated. Generating commit message from update log..."

        # 提取 nix flake update 输出的“Updated input”及其前后版本行
        set -l changes (printf '%s\n' $update_log | grep -A 2 'Updated input' | grep -v '^--$')
        if test (count $changes) -eq 0
            set changes "flake.lock was updated"
        end

        set -l commit_msg "chore(flake): update flake.lock $changes"

        jj commit -m "$commit_msg" flake.lock

        # 关键步骤：将 master 书签移动到刚创建的提交（@-）
        echo "Moving master bookmark to the new commit..."
        jj bookmark set master -r @-

        echo "Pushing changes to remote..."
        jj git push

        set need_rebuild 1
    end

    if test $remote_updated -eq 1
        set need_rebuild 1
    end

    if test $need_rebuild -eq 1
        echo "Rebuilding and switching NixOS configuration..."
        sudo nixos-rebuild switch --flake .#(hostname)
    else
        echo "No remote updates and flake.lock unchanged. No system rebuild needed."
    end

    popd
end
