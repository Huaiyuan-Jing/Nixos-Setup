{
  pkgs,
  hosts,
  lib,
  ...
}: let
  editors = map (host: host.config.home-manager.users.hyjing.programs.nixvim.build.package) (lib.attrValues hosts);
  editor = builtins.head editors;
in
  assert lib.assertMsg (lib.all (other: other.drvPath == editor.drvPath) editors)
  "All hosts must share the same Nixvim package";
    pkgs.runCommand "check-23-nixvim-runtime" {} ''
      export HOME="$TMPDIR/home"
      export XDG_CONFIG_HOME="$HOME/config"
      export XDG_DATA_HOME="$HOME/data"
      export XDG_STATE_HOME="$HOME/state"
      export XDG_CACHE_HOME="$HOME/cache"
      mkdir -p "$HOME" "$TMPDIR/plain" "$TMPDIR/project"
      export TEST_ROOT="$TMPDIR"
      export PATH=${lib.makeBinPath [pkgs.coreutils]}
      ${editor}/bin/nvim --headless -n -c 'lua dofile("${../tests/nixvim/autopairs.lua}")'
      ${editor}/bin/nvim --headless -n -c 'lua dofile("${../tests/nixvim/no-tools.lua}")'
      ${editor}/bin/nvim --headless -n -c 'lua dofile("${../tests/nixvim/autosave.lua}")'
      # Model the environment inherited from a project devShell, using real tools.
      export PATH=${lib.makeBinPath [pkgs.nixd pkgs.alejandra pkgs.coreutils]}
      ${editor}/bin/nvim --headless -n -c 'lua dofile("${../tests/nixvim/project-tools.lua}")'
      touch "$out"
    ''
