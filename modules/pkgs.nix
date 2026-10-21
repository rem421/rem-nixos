{ inputs, pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    # DEV
    neovim
    zed-editor

    # CLI
    curl 
    wget 
    nmap 
    fetch 
    ncdu 
    btop 
    nvibrant 
    jq 
    git
    
    # TUI
    claude-code

    # GIT
    lazygit
    github-cli

    # APPS
    discord
    obsidian
    seanime
    qbittorrent
  ];

  
  # STEAM WITH SLSSTEAM
  programs.steam = {
    enable = true;
    package = pkgs.steam.override {
      extraEnv = {
        LD_AUDIT = "${
          inputs.sls-steam.packages.${pkgs.stdenv.hostPlatform.system}.sls-steam
        }/library-inject.so:${
          inputs.sls-steam.packages.${pkgs.stdenv.hostPlatform.system}.sls-steam
        }/SLSsteam.so";
      };
    };
  };
}

