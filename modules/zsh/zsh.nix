{
  config,
  lib,
  pkgs,
  ...
}: {
  # Fish-like interactive experience: autosuggestions, syntax highlighting,
  # completion, substring history search and auto-expanding abbreviations.
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion = {
      enable = true;
      highlight = "fg=8";
      # Fish also suggests commands/paths that are not in shell history.
      # https://github.com/zsh-users/zsh-autosuggestions/tree/v0.7.1#suggestion-strategy
      strategy = ["history" "completion"];
    };
    syntaxHighlighting.enable = true;

    # Substring history search on Up/Down (the continuation of Fish's prefix
    # search). Both CSI and SS3 arrows are bound because terminals differ.
    historySubstringSearch = {
      enable = true;
      searchUpKey = ["^[[A" "^[OA"];
      searchDownKey = ["^[[B" "^[OB"];
    };
    autocd = true;
    defaultKeymap = "emacs";
    setOptions = [
      "INTERACTIVE_COMMENTS"
      "EXTENDED_GLOB"
      "NO_BEEP"
      "COMPLETE_IN_WORD"
      "ALWAYS_TO_END"
      # Trial command + argument correction; remove CORRECT_ALL for commands only.
      "CORRECT"
      "CORRECT_ALL"
    ];
    history = {
      size = 100000;
      save = 100000;
      ignoreAllDups = true;
      share = true;
    };
    shellAliases = {
      ll = "ls -lah";
      la = "ls -A";
      ".." = "cd ..";
    };

    # zsh-abbr is the closest match to Fish abbreviations: it expands in the
    # command line on space/Enter, and the expanded text stays editable.
    zsh-abbr = {
      enable = true;
      abbreviations = {
        js = "jj status";
        jl = "jj log";
        jd = "jj diff";
        jn = "jj new";
        jsq = "jj squash";
        jg = "jj git";
        jgp = "jj git push";
        jgf = "jj git fetch";
        jund = "jj undo";
        bd = "bypy --downloader aria2c --downloader-arguments '-x 2 -s 2 -k 20M --user-agent=\"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36\" --referer=\"https://pan.baidu.com/\" --file-allocation=none' download";
        vpn = "~/Nixos-Setup/scripts/vpn-up.sh";
        vpnd = "~/Nixos-Setup/scripts/vpn-down.sh";
      };
    };

    # Load individual plugins, not the Oh My Zsh framework.
    plugins = [
      {
        name = "zsh-completions";
        src = pkgs.zsh-completions;
      }
      {
        # https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/sudo
        name = "sudo";
        src = "${pkgs.oh-my-zsh}/share/oh-my-zsh/plugins/sudo";
        file = "sudo.plugin.zsh";
      }
      {
        # https://github.com/ohmyzsh/ohmyzsh/tree/master/plugins/extract
        # `extract` / `x` for every archive format; the backend commands are
        # installed in modules/home/common.nix.
        name = "extract";
        src = "${pkgs.oh-my-zsh}/share/oh-my-zsh/plugins/extract";
        file = "extract.plugin.zsh";
      }
    ];

    # Read only the Home Manager-managed abbreviation file. Without this, a
    # stale ~/.config/zsh/abbreviations would shadow the declarative set.
    localVariables.ABBR_USER_ABBREVIATIONS_FILE = "${config.xdg.configHome}/zsh-abbr/user-abbreviations";

    # zsh-abbr is sourced after compinit; register its completion directory
    # first so `abbr <Tab>` is available.
    initContent = lib.mkMerge [
      (lib.mkOrder 550 ''
        fpath+=(${config.programs.zsh.zsh-abbr.package}/share/zsh/zsh-abbr/completions)
      '')
      (builtins.readFile ./zshrc.zsh + ''
        _update_report_cmd=(${pkgs.python3}/bin/python3 ${./update_report.py})
      '')
    ];
  };

  # Richer prompt and directory jumping. Starship owns PROMPT/RPROMPT;
  # zoxide provides `z` and `zi` on top of the normal `cd`.
  programs.starship = {
    enable = true;
    enableZshIntegration = true;
  };

  # Fuzzy history/file/directory pickers: Ctrl-R, Ctrl-T and Alt-C. zoxide's
  # `zi` also reuses the same fzf binary.
  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    enableZshIntegration = true;
    enableFishIntegration = false;
  };
}
