{
  inputs = {
    ryoku = {
      url = "github:aethctl/Ryoku-on-NixOS/unstable-dev";
    };
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
    };

    # ADDED: Required for your Steam config in pkgs.nix
    sls-steam = {
      url = "github:AceSLS/SLSsteam";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # ADDED: CachyOS Kernel
    nix-cachyos-kernel = {
      url = "github:xddxdd/nix-cachyos-kernel";
    };

    # ADDED: Hermes Agent
    hermes = {
      url = "github:NousResearch/hermes-agent";
    };
  };

  outputs = { self, ryoku, nixpkgs, zen-browser, sls-steam, nix-cachyos-kernel, hermes, ... }@inputs: {
    nixosConfigurations.rem-nixos = nixpkgs.lib.nixosSystem {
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
            zen-browser.packages."x86_64-linux".default
            hermes.packages."x86_64-linux".default
          ];
        })

        # ADDED: CachyOS Kernel implementation (compiling from source)
        ({ pkgs, ... }: {
          nixpkgs.overlays = [
            nix-cachyos-kernel.overlays.pinned
          ];
          boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-latest;
        })
      ];
    };
  };
}