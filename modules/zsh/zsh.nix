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
  prepare = pkgs.writeShellApplication {
    name = "nixos-prepare";
    runtimeInputs = [pkgs.git pkgs.coreutils osConfig.nix.package];
    text = ''
      cache="''${XDG_CACHE_HOME:-$HOME/.cache}/nixos-setup"
      mkdir -p "$cache"
      work=$(mktemp -d "$cache/prepare.XXXXXXXX")
      trap 'rm -rf -- "$work"' EXIT
      export GIT_TERMINAL_PROMPT=0
      git clone --quiet --depth 1 --branch master \
        https://github.com/Huaiyuan-Jing/Nixos-Setup.git "$work"
      cd "$work"
      nix flake update
      nix flake check --no-build --no-update-lock-file
      nix build --no-update-lock-file --out-link "$cache/prepared-${host}" \
        '.#nixosConfigurations.${host}.config.system.build.toplevel'
    '';
  };
in {
  systemd.user.services.nixos-prepare = {
    Unit = {
      Description = "Prebuild the next NixOS update";
      ConditionACPower = true;
    };
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe prepare;
      Nice = 15;
      TimeoutStartSec = "3h";
    };
  };
  systemd.user.timers.nixos-prepare = {
    Unit.Description = "Prepare NixOS updates daily on AC power";
    Timer = {
      OnCalendar = "daily";
      RandomizedDelaySec = "30min";
      Persistent = true;
    };
    Install.WantedBy = ["timers.target"];
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;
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
        vpn = "~/Nixos-Setup/scripts/vpn-up.sh";
        vpnd = "~/Nixos-Setup/scripts/vpn-down.sh";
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
        _update_report_cmd=(${pkgs.python3}/bin/python3 ${./update_report.py})
      '')
    ];
  };

  programs.starship = {
    enable = true;
    enableZshIntegration = true;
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
