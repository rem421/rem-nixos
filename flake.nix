{
  inputs = {

    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    ryoku = {
      url = "github:aethctl/Ryoku-on-NixOS/unstable-dev";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
    };

    # ADDED: Required for your Steam config in pkgs.nix
    sls-steam = {
      url = "github:AceSLS/SLSsteam";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # # ADDED: CachyOS Kernel
    # nix-cachyos-kernel = {
    #   url = "github:xddxdd/nix-cachyos-kernel";
    # };

    # ADDED: Hermes Agent
    hermes = {
      url = "github:NousResearch/hermes-agent";
    };

    # Spicetify
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Craftapps aka vibecoded Adobe
    nix-craftapps = {
      url = "github:olafkfreund/nix-craftapps";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
        inputs.nixpkgs.follows = "nixpkgs";
    };

  };

  outputs = {
    self,
    ryoku,
    nixpkgs,
    zen-browser,
    sls-steam,
    # nix-cachyos-kernel,
    hermes,
    spicetify-nix,
    nix-craftapps,
    antigravity-nix,
    ...
  }@inputs: {
    nixosConfigurations.rem-nixos =
      nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";

        # Passes inputs (like sls-steam) to modules/pkgs.nix
        specialArgs = { inherit inputs; };

        modules = [
          ryoku.nixosModules.default
          ./modules/ryoku.nix
          ./configuration.nix

          # Zen Browser & Hermes packages
          ({ ... }: {
            environment.systemPackages = [
              #zen browser
              zen-browser.packages."x86_64-linux".default

              #hermes agent
              hermes.packages."x86_64-linux".default

              #google antigravity (gemini agent type shit)
              antigravity-nix.packages.x86_64-linux.default # Base App
              antigravity-nix.packages.x86_64-linux.google-antigravity-ide # IDE
              antigravity-nix.packages.x86_64-linux.google-antigravity-cli # CLI
            ];
          })

          # # ADDED: CachyOS Kernel implementation (compiling from source)
          # ({ pkgs, ... }: {
          #   nixpkgs.overlays = [
          #     nix-cachyos-kernel.overlays.pinned
          #   ];
          #   boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-latest;
          # })

          # Craftapps implementation
          nix-craftapps.nixosModules.default
        ];
      };
  };
}
