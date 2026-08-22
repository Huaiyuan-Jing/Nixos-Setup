{
  pkgs,
  inputs,
  ...
}: {
  boot.kernelPackages = let
    chaoticPkgs = inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system};
    cachyLtoVars = builtins.fromJSON (builtins.readFile "${inputs.chaotic.outPath}/pkgs/linux-cachyos/config-vars/cachyos-lto.json");
  in
    chaoticPkgs.linuxPackages_cachyos-lto.cachyOverride {
      cachyVars = cachyLtoVars // {_processor_opt = "NATIVE";};
      configPath = ./structured-config.nix;
      packagesExtend = _kernel: _final: prev: prev // {recurseForDerivations = false;};
    };
}
