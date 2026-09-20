# flake.nix
{
  nixConfig = {
    extra-substituters = [
      "https://noctalia.cachix.org"
      "https://nyx-cache.chaotic.cx/"
    ];
    extra-trusted-public-keys = [
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
    ];
  };
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    lanzaboote = {
      url = "github:nix-community/lanzaboote/master";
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
    aagl = {
      # an-anime-game-launcher
      url = "github:ezKEa/aagl-gtk-on-nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "rust-overlay";
    };
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # My llmit tool
    llmit = {
      url = "git+https://codeberg.org/HYJING/llmit.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    bypy-nix = {
      url = "github:Huaiyuan-Jing/bypy-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Noctalia V5
    noctalia = {
      url = "github:noctalia-dev/noctalia/cachix";
    };
    superfile = {
      url = "github:yorukot/superfile";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    opencode = {
      url = "github:anomalyco/opencode";
    };
    # matt-pocock skills: synced declaratively into ~/.config/opencode/skills/matt
    # (pinned to a rev; bump here to update the skills, then re-lock).
    matt-skills = {
      url = "github:mattpocock/skills/5b15a47f2d7150f545fbcacbfe381787fc0230dc";
      flake = false;
    };
    # ui-ux-pro-max skill family (nextlevelbuilder). Synced declaratively into
    # ~/.config/opencode/skills/uiux from the repo's .claude/skills subdir.
    # Pinned to a rev; bump here to update, then re-lock.
    uiux-skills = {
      url = "github:nextlevelbuilder/ui-ux-pro-max-skill/4aad0584d92131626b16d4ff4d77f0455385013c";
      flake = false;
    };
    # archify skill (tt-a1i/archify): validated HTML architecture/workflow/
    # sequence/dataflow/lifecycle diagrams. Synced declaratively into
    # ~/.config/opencode/skills/archify from the repo's archify/ subdir.
    # Its CLI needs Node.js >=18 on PATH (installed via modules/home/common.nix).
    # Pinned to a rev; bump here to update, then re-lock.
    archify-skills = {
      url = "github:tt-a1i/archify/72c750bb070d95171dbb2244e5b62b1b7da69c12";
      flake = false;
    };
  };
  outputs = {
    self,
    nixpkgs,
    lanzaboote,
    home-manager,
    ...
  } @ inputs: let
    mkHost = {
      hostName,
      extraModules ? [],
      home,
    }:
      nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs;};
        modules =
          [
            inputs.chaotic.nixosModules.default
            lanzaboote.nixosModules.lanzaboote
            ./modules/system/common.nix
          ]
          ++ extraModules
          ++ [
            home-manager.nixosModules.home-manager
            {
              networking.hostName = hostName;
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.extraSpecialArgs = {inherit inputs;};
              home-manager.users.hyjing = home;
              home-manager.backupFileExtension = "bak";
            }
            ({lib, ...}: {
              boot.loader.efi.canTouchEfiVariables = true;
              boot.loader.systemd-boot.enable = lib.mkForce false;
              boot.lanzaboote = {
                enable = true;
                pkiBundle = "/var/lib/sbctl";
                configurationLimit = 10;
              };
            })
          ];
      };
  in {
    nixosConfigurations = let
      mesh = import ./modules/mesh/mesh.nix;
      mkHostConfig = hostName:
        mkHost {
          inherit hostName;
          extraModules = [(./hosts + "/${hostName}/default.nix")];
          home = import (./hosts + "/${hostName}/home.nix");
        };
    in
      builtins.listToAttrs (map (hostName: {
          name = hostName;
          value = mkHostConfig hostName;
        })
        (builtins.attrNames mesh.hosts));
    packages.x86_64-linux."helix-flex-grammar" =
      nixpkgs.legacyPackages.x86_64-linux.callPackage ./pkgs/helix-flex-grammar.nix {};
    packages.x86_64-linux."llama-prism" =
      nixpkgs.legacyPackages.x86_64-linux.callPackage ./pkgs/llama-prism.nix {};
    checks = let
      mesh = import ./modules/mesh/mesh.nix;
      checkFiles = builtins.filter (n: n != "lib.nix" && builtins.match ".*\\.nix" n != null) (builtins.attrNames (builtins.readDir ./checks));
      mkCheck = name:
        import (./checks + "/${name}") {
          lib = nixpkgs.lib;
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          hosts = self.nixosConfigurations;
          inherit inputs mesh;
        };
    in
      nixpkgs.lib.genAttrs ["x86_64-linux"] (system:
        builtins.listToAttrs (map (n: {
            name = builtins.replaceStrings [".nix"] [""] n;
            value = mkCheck n;
          })
          checkFiles));
  };
}
