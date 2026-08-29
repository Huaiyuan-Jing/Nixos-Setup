if status is-interactive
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
    abbr -a bd bypy --downloader aria2c --downloader-arguments \"-x 8 -s 8 -k 1M\" download
    abbr -a spf superfile
    abbr -a vpn ~/Nixos-Setup/scripts/vpn-up.sh
    abbr -a vpnd ~/Nixos-Setup/scripts/vpn-down.sh
end

function localcode --description "Launch OpenCode connecting to remote Desktop Ollama via Tailscale"
    env OLLAMA_HOST="http://desktop.tailf23c91.ts.net:11434" ollama launch opencode $argv
end

function llmit --description "Run llmit connecting to remote Desktop Ollama via Tailscale"
    command llmit -p desktop.tailf23c91.ts.net:11434 -m gemma4:e2b $argv
end

function update --description "Update NixOS flake via jj, commit changes, push, and rebuild"
    pushd ~/Nixos-Setup/ || return 1

    echo "Pulling latest changes via Jujutsu..."
    jj git fetch

    # 将当前工作副本变基到远程主分支，避免分叉
    set -l remote_bookmark "master@origin"
    if jj bookmark list --remote origin | grep -q "$remote_bookmark"
        echo "Rebasing onto $remote_bookmark..."
        jj rebase -d $remote_bookmark
    else
        echo "Remote bookmark $remote_bookmark not found, skipping rebase."
    end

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

        echo "Rebuilding and switching NixOS configuration..."
        sudo nixos-rebuild switch --flake .#(hostname)
    else
        echo "flake.lock did not change. No system rebuild needed."
    end

    popd
end
