{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    bootvine = {
      url = "git+https://codeberg.org/wvhulle/bootvine";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    helium = {
      url = "github:schembriaiden/helium-browser-nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Keep Nixvim's own compatible nixpkgs; project tools come from devShells.
    nixvim.url = "github:nix-community/nixvim";
    aagl = {
      url = "github:ezKEa/aagl-gtk-on-nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "rust-overlay";
    };
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    bypy-nix = {
      url = "github:Huaiyuan-Jing/bypy-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    localllm.url = "tarball+https://codeload.github.com/Huaiyuan-Jing/LocalLLM/tar.gz/de7a0c4a1713360e48aa1f2e48dfca8c92b8d84c58f3e6004924e9c628b17870";
    # Pin skill sources independently of routine flake updates.
    matt-skills = {
      url = "github:mattpocock/skills/5b15a47f2d7150f545fbcacbfe381787fc0230dc";
      flake = false;
    };
    uiux-skills = {
      url = "github:nextlevelbuilder/ui-ux-pro-max-skill/4aad0584d92131626b16d4ff4d77f0455385013c";
      flake = false;
    };
    archify-skills = {
      url = "github:tt-a1i/archify/72c750bb070d95171dbb2244e5b62b1b7da69c12";
      flake = false;
    };
  };
  outputs = inputs: let
    inherit (inputs.nixpkgs) lib;
    mesh = import ./modules/mesh/mesh.nix;
    mkHost = hostName: lib.nixosSystem {
      specialArgs = {inherit inputs;};
      modules = [
        inputs.chaotic.nixosModules.nyx-overlay
        inputs.chaotic.nixosModules.nyx-cache
        inputs.lanzaboote.nixosModules.lanzaboote
        inputs.bootvine.nixosModules.default
        ./modules/system/common.nix
        ./hosts/${hostName}
        ./modules/syncthing/pairing.nix
        inputs.home-manager.nixosModules.home-manager
        {
          networking.hostName = hostName;
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            extraSpecialArgs = {inherit inputs;};
            users.hyjing.imports = [./modules/home/common.nix ./hosts/${hostName}/home.nix];
            backupFileExtension = "bak";
          };
        }
      ];
    };
  in {
    nixosConfigurations = lib.genAttrs (builtins.attrNames mesh.hosts) mkHost;
  };
}
