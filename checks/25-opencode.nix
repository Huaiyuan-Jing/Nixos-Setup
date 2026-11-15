# Public seams: every host's Home Manager packages, the installed CLI, and the
# zsh wrappers that make `opencode`/`oc` the entry points.
#
# The nixpkgs `opencode` is a from-source v2 build. The third-party llm-agents
# `opencode2` was removed because its persistent PTY daemon is a dynamically
# linked glibc binary that cannot exec on NixOS (see modules/opencode/README.md
# and checks/opencode-runtime.py for the PTY probe).
{
  lib,
  pkgs,
  hosts,
  ...
}: let
  c = import ./lib.nix {inherit lib pkgs;};
  opencode = pkgs.opencode;
  assertHost = host: name: let
    home = host.config.home-manager.users.hyjing;
  in
    lib.assertMsg (lib.any (p: p.drvPath == host.pkgs.opencode.drvPath) home.home.packages)
    "${name}: Home Manager must install the nixpkgs opencode"
    && lib.assertMsg (lib.all (p: !(lib.isDerivation p) || (p.pname or p.name or "") != "opencode2") home.home.packages)
    "${name}: the third-party opencode2 package must stay uninstalled";

  # The zsh config is source-managed, so assert the wrappers on it.
  zshConfig = builtins.readFile ../modules/zsh/zshrc.zsh;
  wrappersOk =
    lib.assertMsg (lib.hasInfix "opencode()" zshConfig)
    "zsh must define the opencode wrapper"
    && lib.assertMsg (lib.hasInfix "env TERM=xterm-256color opencode" zshConfig)
    "the opencode wrapper must set TERM=xterm-256color"
    && lib.assertMsg (lib.hasInfix "oc()" zshConfig)
    "zsh must define the oc wrapper"
    && lib.assertMsg (!(lib.hasInfix "opencode2" zshConfig))
    "zsh must not reference the removed opencode2 CLI";

  # Stands in for the real CLI so the runtime probe can inspect TERM and argv.
  fakeOpencode = pkgs.writeScript "fake-opencode" ''
    #!${pkgs.runtimeShell}
    printf 'TERM=%s\n' "$TERM"
    printf 'ARGS=%s\n' "$*"
  '';
in
  (c.mkHostCheck "25-opencode" assertHost (lib.attrValues hosts)).overrideAttrs (old: {
    ok = old.ok && wrappersOk;
    buildCommand = ''
      export HOME="$TMPDIR/home"
      export XDG_CONFIG_HOME="$HOME/.config"
      export XDG_DATA_HOME="$HOME/.local/share"
      export XDG_CACHE_HOME="$HOME/.cache"
      export XDG_STATE_HOME="$HOME/.local/state"
      mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"
      version="$(${pkgs.coreutils}/bin/timeout 30s ${lib.getExe opencode} --version)"
      printf '%s\n' "$version"
      test "$version" = ${lib.escapeShellArg "opencode v${opencode.version}"}

      # Behavioural probe: every zsh entry point must run opencode with TERM
      # overridden, even when the inherited TERM is Ghostty's xterm-ghostty.
      fakebin="$TMPDIR/fakebin"
      mkdir -p "$fakebin"
      install -m 0755 ${fakeOpencode} "$fakebin/opencode"
      export PATH="$fakebin:$PATH"
      for name in opencode oc; do
        result="$(TERM=xterm-ghostty ${pkgs.zsh}/bin/zsh -f -c "source ${../modules/zsh/zshrc.zsh}; $name hello world")"
        printf '%s -> %s\n' "$name" "$result"
        printf '%s\n' "$result" | ${pkgs.gnugrep}/bin/grep -qx 'TERM=xterm-256color'
        printf '%s\n' "$result" | ${pkgs.gnugrep}/bin/grep -qx 'ARGS=hello world'
      done
      touch "$out"
    '';
  })
