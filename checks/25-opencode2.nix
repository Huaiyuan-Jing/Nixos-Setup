# Public seams: every host's Home Manager packages, the installed CLI, and the
# zsh wrappers that make opencode2 the default `opencode`/`oc` command.
{
  lib,
  pkgs,
  hosts,
  inputs,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  packageFor = system: inputs.llm-agents.packages.${system}.opencode2;
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
    expected = packageFor host.pkgs.stdenv.hostPlatform.system;
  in
    lib.assertMsg (lib.any (p: p.drvPath == expected.drvPath) home.home.packages)
    "${name}: Home Manager must install opencode2 from the locked llm-agents input"
    && lib.assertMsg (lib.all (p: p.drvPath != host.pkgs.opencode.drvPath) home.home.packages)
    "${name}: the nixpkgs opencode must stay uninstalled; opencode2 is the only CLI";

  # The zsh config is source-managed, so assert the wrappers on it.
  zshConfig = builtins.readFile ../modules/zsh/zshrc.zsh;
  wrappersOk =
    lib.assertMsg (lib.hasInfix "opencode2()" zshConfig)
    "zsh must define the opencode2 wrapper"
    && lib.assertMsg (lib.hasInfix "env TERM=xterm-256color opencode2" zshConfig)
    "the opencode2 wrapper must set TERM=xterm-256color"
    && lib.assertMsg (lib.hasInfix "opencode()" zshConfig)
    "zsh must bind `opencode` to opencode2"
    && lib.assertMsg (lib.hasInfix "oc()" zshConfig)
    "zsh must bind `oc` to opencode2";

  # Stands in for the real CLI so the runtime probe can inspect TERM and argv.
  fakeOpencode2 = pkgs.writeScript "fake-opencode2" ''
    #!${pkgs.runtimeShell}
    printf 'TERM=%s\n' "$TERM"
    printf 'ARGS=%s\n' "$*"
  '';

  opencode2 = packageFor pkgs.stdenv.hostPlatform.system;
in
  (c.mkHostCheck "25-opencode2" assertHost (lib.attrValues hosts)).overrideAttrs (old: {
    ok = old.ok && wrappersOk;
    buildCommand = ''
      export HOME="$TMPDIR/home"
      export XDG_CONFIG_HOME="$HOME/.config"
      export XDG_DATA_HOME="$HOME/.local/share"
      export XDG_CACHE_HOME="$HOME/.cache"
      export XDG_STATE_HOME="$HOME/.local/state"
      mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"
      version="$(${pkgs.coreutils}/bin/timeout 30s ${lib.getExe opencode2} --version)"
      printf '%s\n' "$version"
      test "$version" = ${lib.escapeShellArg "opencode v${opencode2.version}"}

      # Behavioural probe: every zsh entry point must run opencode2 with TERM
      # overridden, even when the inherited TERM is Ghostty's xterm-ghostty.
      fakebin="$TMPDIR/fakebin"
      mkdir -p "$fakebin"
      install -m 0755 ${fakeOpencode2} "$fakebin/opencode2"
      export PATH="$fakebin:$PATH"
      for name in opencode oc opencode2; do
        result="$(TERM=xterm-ghostty ${pkgs.zsh}/bin/zsh -f -c "source ${../modules/zsh/zshrc.zsh}; $name hello world")"
        printf '%s -> %s\n' "$name" "$result"
        printf '%s\n' "$result" | ${pkgs.gnugrep}/bin/grep -qx 'TERM=xterm-256color'
        printf '%s\n' "$result" | ${pkgs.gnugrep}/bin/grep -qx 'ARGS=hello world'
      done
      touch "$out"
    '';
  })
