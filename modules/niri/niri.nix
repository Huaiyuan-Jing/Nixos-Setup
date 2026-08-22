{
  config,
  lib,
  ...
}: let
  cfg = config.niriRepoPath;
in {
  options.niriRepoPath = lib.mkOption {
    type = lib.types.path;
    default = /home/hyjing/Nixos-Setup/modules/niri/niri;
    description = "Path to the live niri config directory, linked out-of-store so the gitignored layout file reaches niri.";
  };
  config.xdg.configFile."niri".source = config.lib.file.mkOutOfStoreSymlink cfg;
}
