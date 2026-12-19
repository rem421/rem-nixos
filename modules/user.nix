{ config, pkgs, ... }:

{
  users.users.rem = {
    isNormalUser = true;
    extraGroups = [ "networkmanager" "wheel" "gamemode" ];
  };

  programs.coolercontrol.enable = true;

  users.defaultUserShell = pkgs.zsh;
  environment.localBinInPath = true;

  environment.sessionVariables = {
    BROWSER = "zen";
  };

  #programs.starship.enable = lib.mkForce false;

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;

    shellAliases = {
      rebuild = "sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos";
      nixtest = "sudo nixos-rebuild test --flake /etc/nixos#rem-nixos";
      nixup = "cd /etc/nixos && sudo nix flake update nixpkgs && sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos";
      nixconf = "cd /etc/nixos";
      gens = "nixos-rebuild list-generations";
      confcode = "zeditor /etc/nixos";

      # Raspberry Pi 5 & ROS 2
      rpi = "ssh rpi5";
      rpivnc = "$HOME/.local/bin/rpivnc";
      rpignome = "remmina -c rdp://rem@rpi5";
      ros = "distrobox enter ros2";

      # Master's thesis live LaTeX preview (auto-compiles & live-reloads crisp white PDF pages in Zathura)
      mgr = "cd ~/dev/magisterka/tex && (zathura --config-dir ~/dev/magisterka/tex/.zathura main.pdf >/dev/null 2>&1 &) && latexmk -pvc -pdf -shell-escape -interaction=nonstopmode main.tex";
    };

    ohMyZsh = {
      enable = true;
      plugins = [ "git" "sudo" "z" "colored-man-pages" ];
      theme = "robbyrussell";
    };
  };
}
