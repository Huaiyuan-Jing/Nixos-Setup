{
  config,
  ...
}: {
  xdg.configFile."niri".source = config.lib.file.mkOutOfStoreSymlink /home/hyjing/Nixos-Setup/modules/niri/niri;
}
