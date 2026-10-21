{ config, lib, pkgs, ... }:

{
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;

  imports = [ 
    ./hardware-configuration.nix        
    ./modules/nvidia.nix
    ./modules/pkgs.nix
    ./modules/ryoku.nix
    ./modules/system-configuration.nix
    ./modules/user.nix
    ./modules/vscode.nix
  ];

  # State Version (Nigdy nie zmieniaj)
  system.stateVersion = "26.05";
}