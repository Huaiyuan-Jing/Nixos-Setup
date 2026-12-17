{
  inputs,
  lib,
  ...
}: {
  imports = [inputs.aagl.nixosModules.default];

  programs.sleepy-launcher.enable = true;
  programs.honkers-railway-launcher.enable = true;
  # aagl tracks unstable but still advertises 26.11. Skip only for 27.05.
  aagl.enableNixpkgsReleaseBranchCheck = lib.trivial.release != "27.05";
}
