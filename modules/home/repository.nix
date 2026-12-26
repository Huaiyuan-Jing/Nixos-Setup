{config, lib, ...}: {
  options.nixosRepoPath = lib.mkOption {
    type = lib.types.path;
    default = "${config.home.homeDirectory}/Nixos-Setup";
    description = "Absolute path to the live Jujutsu checkout used by desktop tools and system updates.";
  };
}
