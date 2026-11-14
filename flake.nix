# flake.nix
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
    # Keep llm-agents' tested nixpkgs revision for its prebuilt opencode2 package.
    llm-agents.url = "github:numtide/llm-agents.nix";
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
    bypy-nix = {
      url = "github:Huaiyuan-Jing/bypy-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Horizon: Minecraft Java Edition rewritten in Rust. Both hosts install
    # packages.default (the launcher) via modules/home/common.nix; game files
    # still come from the user's own Minecraft copy at runtime.
    horizon = {
      url = "github:horizon-rust/horizon";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Superpowers v7.0.2: OpenCode V2 loads the pinned repo directory as a
    # plugin; it registers skills and injects its workflow bootstrap.
    # Bump the rev here, then re-lock to update both hosts together.
    superpowers = {
      url = "github:obra/superpowers/22f0b463e7a5e579904dd6211a520321035526f7";
      flake = false;
    };
    # Matt Pocock's skills supplement Superpowers.
    # The whole repo is symlinked into ~/.config/opencode/skills/matt.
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
            # Import only the overlay and cache; keep the registry entry
            # explicit. nyx-registry also manages the Nix search path, which
            # previously caused a nix.nixPath deprecation warning.
            inputs.chaotic.nixosModules.nyx-overlay
            inputs.chaotic.nixosModules.nyx-cache
            ({...}: {
              nix.registry.chaotic.flake = inputs.chaotic;
            })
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
