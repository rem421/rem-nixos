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

    # CachyOS Kernel (Zakomentowane na czas ustawiania wentylatorów)
    # nix-cachyos-kernel = {
    #   url = "github:xddxdd/nix-cachyos-kernel";
    # };
  };

  # CachyOS kernel usunięty również z argumentów outputs
  outputs = { self, ryoku, nixpkgs, zen-browser, sls-steam, /* nix-cachyos-kernel, */ ... }@inputs: {
    nixosConfigurations.rem-nixos = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      
      # Passes inputs (like sls-steam) to modules/pkgs.nix
      specialArgs = { inherit inputs; };
      
      modules = [
        ryoku.nixosModules.default
        ./modules/ryoku.nix
        ./configuration.nix
        
        # Zen Browser module
        ({ ... }: {
          environment.systemPackages = [
            zen-browser.packages."x86_64-linux".default
          ];
        })

        # CachyOS Kernel implementation (Zakomentowane)
        # ({ pkgs, ... }: {
        #   nixpkgs.overlays = [
        #     nix-cachyos-kernel.overlays.pinned
        #   ];
        #   boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-latest;
        # })
      ];
    };
  };
}