# checks/29-zsh.nix
# Pins the shell migration: both hosts use Zsh through Home Manager, with the
# Fish-like interactive stack and every former Fish abbreviation/function.
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  expectedAbbrs = {
    js = "jj status";
    jl = "jj log";
    jd = "jj diff";
    jn = "jj new";
    jsq = "jj squash";
    jg = "jj git";
    jgp = "jj git push";
    jgf = "jj git fetch";
    jund = "jj undo";
    vpn = "~/Nixos-Setup/scripts/vpn-up.sh";
    vpnd = "~/Nixos-Setup/scripts/vpn-down.sh";
  };
  zshrc = builtins.readFile ../modules/zsh/zshrc.zsh;
  # The check-level `pkgs` has no allowUnfree config, required by unrar. Use a
  # host's configured package set for the archive backends instead.
  backendPkgs = (builtins.head (lib.attrValues hosts)).pkgs;
  # Backends consumed by the pinned Oh My Zsh extract plugin. Keep this list in
  # sync with modules/home/common.nix and the plugin's case branches.
  extractPackages = with backendPkgs; [
    p7zip
    unrar
    unzip
    cabextract
    rpm
    lzip
    lz4
    lrzip
    zpaq
    qpdf
    binutils-unwrapped
    gnutar
    gzip
    bzip2
    xz
    zstd
    cpio
    pigz
    pbzip2
    pixz
  ];
  extractBackends = map lib.getName extractPackages;
  extractCommands = [
    "7za"
    "unrar"
    "unzip"
    "cabextract"
    "rpm2cpio"
    "lzip"
    "lz4"
    "lrzuntar"
    "lrunzip"
    "zpaq"
    "zlib-flate"
    "ar"
    "tar"
    "gzip"
    "gunzip"
    "uncompress"
    "bzip2"
    "bunzip2"
    "xz"
    "xzcat"
    "lzcat"
    "unlzma"
    "zstd"
    "zstdcat"
    "unzstd"
    "cpio"
    "pigz"
    "pbzip2"
    "pixz"
  ];
  # Execute the documented command with stubs: never rebuild or invoke sudo.
  rebuildExample =
    lib.findFirst
    (lib.hasPrefix "sudo nixos-rebuild switch --flake ")
    (throw "The Zsh README must contain a deployment command")
    (lib.splitString "\n" (builtins.readFile ../modules/zsh/README.md));
  rebuildProbe = pkgs.writeText "zsh-rebuild-example.zsh" ''
    setopt EXTENDED_GLOB
    hostname() { print -r -- desktop; }
    sudo() {
      [[ $# == 4 && $1 == nixos-rebuild && $2 == switch && $3 == --flake && $4 == '.#desktop' ]]
    }
    ${rebuildExample}
  '';
  structure =
    lib.assertMsg (!(builtins.pathExists ../modules/fish))
    "modules/fish must stay deleted after the Zsh migration"
    && lib.assertMsg (lib.hasInfix "opencode2()" zshrc)
    "zshrc must define the opencode2 wrapper"
    && lib.assertMsg (lib.hasInfix "update()" zshrc)
    "zshrc must define the update function"
    && lib.assertMsg (lib.hasInfix "export GPG_TTY" zshrc)
    "zshrc must export GPG_TTY before refreshing the agent"
    && lib.assertMsg (lib.hasInfix "gpg-connect-agent updatestartuptty" zshrc)
    "zshrc must refresh the GPG agent's startup TTY"
    && lib.assertMsg (lib.hasInfix "matcher-list 'm:{a-zA-Z}={A-Za-z}'" zshrc)
    "zshrc must complete paths case-insensitively"
    && lib.assertMsg (!(lib.hasInfix "PROMPT=" zshrc) && !(lib.hasInfix "RPROMPT=" zshrc))
    "Starship must own the prompt; zshrc must not set PROMPT/RPROMPT";
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
    zsh = home.programs.zsh;
    abbrs = zsh.zsh-abbr.abbreviations;
  in
    lib.assertMsg zsh.enable "${name}: Home Manager must enable Zsh"
    && lib.assertMsg host.config.programs.zsh.enable "${name}: the system must enable Zsh"
    && lib.assertMsg (!host.config.programs.fish.enable) "${name}: Fish must stay disabled"
    && lib.assertMsg (!home.programs.fish.enable) "${name}: Home Manager Fish must stay disabled"
    && lib.assertMsg (lib.getName host.config.users.users.hyjing.shell == "zsh")
    "${name}: the login shell must be Zsh"
    && lib.assertMsg (lib.any (p: lib.getName p == "zsh") home.home.packages)
    "${name}: Home Manager must install Zsh"
    && lib.assertMsg host.config.programs.zsh.enableCompletion
    "${name}: system Zsh completion must be enabled"
    && lib.assertMsg (!host.config.programs.zsh.enableGlobalCompInit)
    "${name}: the system must not run compinit twice"
    && lib.assertMsg (host.config.programs.zsh.promptInit == "")
    "${name}: the NixOS default prompt must stay disabled"
    && lib.assertMsg zsh.enableCompletion "${name}: Zsh completion must be enabled"
    && lib.assertMsg zsh.autosuggestion.enable "${name}: Zsh autosuggestions must be enabled"
    && lib.assertMsg (zsh.autosuggestion.strategy == ["history" "completion"])
    "${name}: autosuggestions must fall back to completion when history has no match"
    && lib.assertMsg zsh.historySubstringSearch.enable
    "${name}: Up/Down must search history by substring"
    && lib.assertMsg (
      lib.all (key: builtins.elem key zsh.historySubstringSearch.searchUpKey) ["^[[A" "^[OA"]
    )
    "${name}: Up must stay bound in both CSI and SS3 terminals"
    && lib.assertMsg (
      lib.all (key: builtins.elem key zsh.historySubstringSearch.searchDownKey) ["^[[B" "^[OB"]
    )
    "${name}: Down must stay bound in both CSI and SS3 terminals"
    && lib.assertMsg zsh.syntaxHighlighting.enable "${name}: Zsh syntax highlighting must be enabled"
    && lib.assertMsg zsh.autocd "${name}: Zsh autocd must be enabled"
    && lib.assertMsg (zsh.defaultKeymap == "emacs")
    "${name}: Zsh must use the Emacs keymap"
    && lib.assertMsg (zsh.history.size == 100000 && zsh.history.save == 100000)
    "${name}: Zsh history must keep 100000 entries"
    && lib.assertMsg (zsh.history.ignoreAllDups && zsh.history.share)
    "${name}: Zsh history must ignore duplicates and be shared"
    && lib.assertMsg zsh.zsh-abbr.enable "${name}: zsh-abbr must be enabled"
    && lib.assertMsg (lib.any (p: p.name == "zsh-abbr") zsh.plugins)
    "${name}: zsh-abbr must be loaded as a Home Manager plugin"
    && lib.assertMsg (lib.any (p: p.name == "zsh-completions") zsh.plugins)
    "${name}: zsh-completions must be loaded as a Home Manager plugin"
    && lib.assertMsg (lib.any (p:
      p.name
      == "sudo"
      && toString p.src == "${host.pkgs.oh-my-zsh}/share/oh-my-zsh/plugins/sudo"
      && p.file == "sudo.plugin.zsh")
    zsh.plugins)
    "${name}: Home Manager must load the standalone sudo plugin from locked nixpkgs"
    && lib.assertMsg (lib.any (p:
      p.name
      == "extract"
      && toString p.src == "${host.pkgs.oh-my-zsh}/share/oh-my-zsh/plugins/extract"
      && p.file == "extract.plugin.zsh")
    zsh.plugins)
    "${name}: Home Manager must load the standalone extract plugin from locked nixpkgs"
    && lib.assertMsg (
      lib.all (pkg: lib.any (p: lib.getName p == pkg) home.home.packages) extractBackends
    )
    "${name}: every archive backend for the zsh extract plugin must be installed"
    && lib.assertMsg (!zsh.oh-my-zsh.enable)
    "${name}: loading standalone plugins must not enable the Oh My Zsh framework"
    && lib.assertMsg (lib.hasSuffix "zsh-abbr/user-abbreviations" zsh.localVariables.ABBR_USER_ABBREVIATIONS_FILE)
    "${name}: zsh-abbr must read the Home Manager abbreviation file"
    && lib.assertMsg (home.programs.starship.enable && home.programs.starship.enableZshIntegration)
    "${name}: Starship must provide the prompt"
    && lib.assertMsg (home.programs.zoxide.enable && home.programs.zoxide.enableZshIntegration)
    "${name}: zoxide must provide z/zi"
    && lib.assertMsg (home.programs.fzf.enable && home.programs.fzf.enableZshIntegration)
    "${name}: fzf must be enabled with its Zsh key bindings"
    && lib.assertMsg (lib.any (p: lib.getName p == "fzf") home.home.packages)
    "${name}: fzf must be installed for zoxide's interactive zi"
    && lib.assertMsg (lib.all (key: builtins.hasAttr key abbrs) (builtins.attrNames expectedAbbrs))
    "${name}: every former Fish abbreviation must be declared in zsh-abbr"
    && lib.assertMsg (lib.all (key: abbrs.${key} == expectedAbbrs.${key}) (builtins.attrNames expectedAbbrs))
    "${name}: former Fish abbreviations must keep their commands"
    && lib.assertMsg (lib.hasPrefix "bypy --downloader aria2c" abbrs.bd && lib.hasSuffix "--file-allocation=none' download" abbrs.bd)
    "${name}: the bd abbreviation must keep the bypy downloader command"
    && lib.assertMsg (zsh.shellAliases.ll == "ls -lah" && zsh.shellAliases.la == "ls -A" && zsh.shellAliases.".." == "cd ..")
    "${name}: common aliases must be declared"
    && lib.assertMsg (home.programs.direnv.enable && home.programs.direnv.nix-direnv.enable)
    "${name}: direnv and nix-direnv must be enabled"
    && lib.assertMsg home.programs.direnv.enableZshIntegration
    "${name}: direnv must hook into Zsh"
    && lib.assertMsg (!home.programs.direnv.enableFishIntegration)
    "${name}: direnv must not hook into Fish"
    && lib.assertMsg (lib.hasInfix "GPG_TTY" zsh.initContent)
    "${name}: the generated .zshrc must export GPG_TTY"
    && lib.assertMsg (lib.hasInfix "starship init zsh" zsh.initContent)
    "${name}: the generated .zshrc must initialize Starship"
    && lib.assertMsg (lib.hasInfix "zoxide init zsh" zsh.initContent)
    "${name}: the generated .zshrc must initialize zoxide"
    && lib.assertMsg (lib.hasInfix "opencode2()" zsh.initContent && lib.hasInfix "update()" zsh.initContent)
    "${name}: the generated .zshrc must contain the former Fish functions";
in
  (c.mkHostCheck "29-zsh" assertHost (lib.attrValues hosts)).overrideAttrs (old: {
    ok = old.ok && structure;
    buildCommand = ''
      export PATH=${lib.makeBinPath (extractPackages ++ [pkgs.jujutsu])}:$PATH
      for cmd in ${lib.escapeShellArgs extractCommands}; do
        command -v "$cmd" >/dev/null || {
          echo "missing extract backend: $cmd" >&2
          exit 1
        }
      done
      ${pkgs.zsh}/bin/zsh -n ${../modules/zsh/zshrc.zsh}
      ${pkgs.zsh}/bin/zsh -f ${rebuildProbe}
      ${pkgs.zsh}/bin/zsh -f -c 'source ${../modules/zsh/zshrc.zsh}; (( $+functions[update] && $+functions[opencode2] && $+functions[opencode] && $+functions[oc] ))'
      ${pkgs.zsh}/bin/zsh -f ${./zsh-update.zsh} ${../modules/zsh/zshrc.zsh}
      ${lib.concatMapStringsSep "\n" (host: let
        home = host.config.home-manager.users.hyjing;
        sudoPlugin =
          lib.findFirst (p: p.name == "sudo")
          (throw "${host.config.networking.hostName}: sudo plugin missing")
          home.programs.zsh.plugins;
        extractPlugin =
          lib.findFirst (p: p.name == "extract")
          (throw "${host.config.networking.hostName}: extract plugin missing")
          home.programs.zsh.plugins;
      in ''
        export HOME="$TMPDIR/${host.config.networking.hostName}"
        export TERM=xterm-256color
        mkdir -p "$HOME"
        ${pkgs.coreutils}/bin/timeout 30s ${pkgs.zsh}/bin/zsh -f ${./zsh-autosuggestions.zsh} \
          ${pkgs.zsh-autosuggestions}/share/zsh-autosuggestions/zsh-autosuggestions.zsh \
          ${lib.escapeShellArgs home.programs.zsh.autosuggestion.strategy}
        ${pkgs.coreutils}/bin/timeout 30s ${pkgs.zsh}/bin/zsh -f ${./zsh-sudo.zsh} \
          ${sudoPlugin.src}/${sudoPlugin.file} ${pkgs.zsh}/bin/zsh
        ${pkgs.coreutils}/bin/timeout 60s ${pkgs.zsh}/bin/zsh -f ${./zsh-extract.zsh} \
          ${extractPlugin.src}/${extractPlugin.file}
      '') (lib.attrValues hosts)}
      touch "$out"
    '';
  })
