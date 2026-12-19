{ inputs, pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    # DEV
    neovim
    zed-editor
    firefox
    nil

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
    gemini-cli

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
    spotify
    hydralauncher
  ];

  programs.craftapps = {
      enable = true;
      apps.photocraft.enable = true;
      apps.vectorcraft.enable = true;
      apps.pdfcraft.enable = true;
      apps.lightcraft.enable = true;
      apps.gridcraft.enable = true;
      apps.wordcraft.enable = true;
      apps.deckcraft.enable = true;
    };


  # GameMode – przełącza CPU governor na performance i podbija priorytet gier (gamemoderun)
  programs.gamemode = {
    enable = true;
    settings.general = {
      renice = 10;
    };
  };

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
