{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  plugin = name: {
    inherit name;
    src = "${pkgs.oh-my-zsh}/share/oh-my-zsh/plugins/${name}";
    file = "${name}.plugin.zsh";
  };
  host = osConfig.networking.hostName;
  mesh = import ../mesh/mesh.nix;
  peer = mesh.cachePeers.${host} or null;
  evaluator = pkgs.writeShellApplication {
    name = "nixos-evaluate";
    runtimeInputs = [pkgs.git osConfig.nix.package pkgs.python3];
    text = ''
      exec python3 ${./evaluate.py} "$@"
    '';
  };
  builder = pkgs.writeShellApplication {
    name = "nixos-build";
    runtimeInputs = [osConfig.nix.package pkgs.curl pkgs.iproute2 pkgs.python3 osConfig.services.tailscale.package];
    text = if peer == null then ''
      exec nix "$@"
    '' else ''
      exec python3 ${./peer_cache.py} ${peer} ${mesh.hosts.${peer}.tailnetIP} ${toString mesh.ports.nixCache} "$@"
    '';
  };
  sampleHash = builtins.substring 0 32 (baseNameOf "${pkgs.gnugrep}");
  prepare = pkgs.writeShellApplication {
    name = "nixos-prepare";
    runtimeInputs = [pkgs.git osConfig.nix.package pkgs.python3];
    text = ''
      export GIT_TERMINAL_PROMPT=0
      exec python3 ${./candidate.py} prepare ${lib.getExe builder}
    '';
  };
in {
  systemd.user.services.nixos-warm = {
    Unit = {
      Description = "Warm the local NixOS evaluation cache after edits";
      ConditionPathExists = "${config.nixosRepoPath}/flake.nix";
    };
    Service = {
      WorkingDirectory = "${config.nixosRepoPath}";
      ExecStart = lib.concatStringsSep " " [
        "${lib.getExe pkgs.watchexec} --postpone --debounce 5s --on-busy-update queue"
        "--ignore .jj --ignore .git --ignore docs --ignore tests --exts nix,lock --shell=none --"
        "${lib.getExe evaluator} --offline"
      ];
      Nice = 15;
      Restart = "on-failure";
    };
    Install.WantedBy = ["default.target"];
  };
  systemd.user.services.nixos-prepare = {
    Unit = {
      Description = "Prebuild the next NixOS update";
      ConditionACPower = true;
    };
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe prepare;
      ExecStartPost = lib.mkIf (peer != null) "-${lib.getExe builder} sample ${sampleHash}";
      Nice = 15;
      TimeoutStartSec = "3h";
    };
  };
  systemd.user.timers.nixos-prepare = {
    Unit.Description = "Refresh NixOS candidates on AC power";
    Timer = {
      OnCalendar = "*:00,30";
      RandomizedDelaySec = "3min";
      Persistent = true;
    };
    Install.WantedBy = ["timers.target"];
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    # Sort completion filenames bytewise only during discovery; retain compaudit.
    completionInit = "autoload -U compinit && LC_ALL=C compinit";
    autosuggestion = {
      enable = true;
      highlight = "fg=8";
      strategy = ["history" "completion"];
    };
    syntaxHighlighting.enable = true;

    # Terminals send either CSI or SS3 arrows.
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
        vpn = lib.escapeShellArg "${config.nixosRepoPath}/scripts/vpn-up.sh";
        vpnd = lib.escapeShellArg "${config.nixosRepoPath}/scripts/vpn-down.sh";
      };
    };

    plugins = [
      {name = "zsh-completions"; src = pkgs.zsh-completions;}
      (plugin "sudo")
      (plugin "extract")
    ];

    # Prevent stale ~/.config/zsh/abbreviations from shadowing this set.
    localVariables.ABBR_USER_ABBREVIATIONS_FILE = "${config.xdg.configHome}/zsh-abbr/user-abbreviations";

    # zsh-abbr loads after compinit; register its completions first.
    initContent = lib.mkMerge [
      (lib.mkOrder 550 ''
        fpath+=(${config.programs.zsh.zsh-abbr.package}/share/zsh/zsh-abbr/completions)
      '')
      (builtins.readFile ./zshrc.zsh + ''
        _update_repo=${lib.escapeShellArg (toString config.nixosRepoPath)}
        _update_report_cmd=(${pkgs.python3}/bin/python3 ${./update_report.py})
        _update_candidate_cmd=(${pkgs.python3}/bin/python3 ${./candidate.py})
        _update_eval_cmd=(${lib.getExe evaluator})
        _update_builder=${lib.getExe builder}
      '')
    ];
  };

  programs.starship = {
    enable = true;
    enableZshIntegration = true;
    settings.character.success_symbol = "[❯](bold)";
  };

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
