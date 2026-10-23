{ config, pkgs, ... }:

{
  users.users.rem = {
    isNormalUser = true;
    extraGroups = [ "networkmanager" "wheel" ]; 
  };

  programs.coolercontrol.enable = true;

  users.defaultUserShell = pkgs.zsh;
  environment.localBinInPath = true;

  environment.sessionVariables = {
    BROWSER = "zen";
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;

    shellAliases = {
      update = "sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos";
      rebuild = "sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos";
      nixtest = "sudo nixos-rebuild test --flake /etc/nixos#rem-nixos";
      nixup = "cd /etc/nixos && sudo nix flake update nixpkgs && sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos";
      nixconf = "cd /etc/nixos";
      gens = "nixos-rebuild list-generations";
      confcode = "code /etc/nixos";
    };
    
    #ohMyZsh = {
    #  enable = true;
    #  plugins = [ "git" "sudo" "z" "colored-man-pages" ];
    #  theme = "agnoster"; 
    #};
  };
}