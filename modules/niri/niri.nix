{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.niriRepoPath;
in {
  options.niriRepoPath = lib.mkOption {
    type = lib.types.path;
    default = "${config.nixosRepoPath}/modules/niri/niri";
    description = "Path to the live niri config directory, linked out-of-store so the gitignored layout file reaches niri.";
  };
  options.niriLayoutSeed = lib.mkOption {
    type = lib.types.path;
    default = pkgs.writeText "empty-layout.kdl" "";
    description = "Initial contents of the local Niri layout on first activation.";
  };

  # A fresh checkout lacks the ignored layout included by niri. Seed an
  # editable copy once; subsequent switches leave even a dangling link alone.
  config.home.activation.seedNiriLayout = lib.hm.dag.entryAfter ["writeBoundary"] ''
    layout=${lib.escapeShellArg "${toString config.niriRepoPath}/cfg/layout.kdl"}
    if [[ ! -e "$layout" && ! -L "$layout" ]]; then
      run ${pkgs.coreutils}/bin/cp --update=none --no-preserve=mode -T \
        ${config.niriLayoutSeed} "$layout"
    fi
  '';

  config.xdg.configFile."niri".source = config.lib.file.mkOutOfStoreSymlink cfg;
}
