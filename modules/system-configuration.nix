{ config, lib, pkgs, ... }:

{
  boot.loader.grub.enable = true;
  boot.loader.grub.efiSupport = true;
  boot.loader.grub.device = "nodev";
  boot.loader.grub.useOSProber = true;
  boot.loader.grub.efiInstallAsRemovable = true;

  networking.hostName = "rem-nixos";
  networking.networkmanager.enable = true;

  time.timeZone = "Europe/Warsaw";

  # Complete English system locale to eliminate Perl warnings and set English UI
  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # Polish keyboard layout in the TTY console
  console.keyMap = "pl";

  security.pam.services.swaylock = {};
  security.pam.services.hyprlock = {};

  services.udisks2.enable = true;
  services.gvfs.enable = true;

  # Automatyczne montowanie pendrive'ów / dysków USB bez ręcznego klikania mount
  environment.systemPackages = [ pkgs.udiskie pkgs.usbutils ];

  # Sony PlayStation Eye (1415:2000): wyłącz USB autosuspend i pozwól grupie wheel
  # na bezhasłowy reset USB przez ~/.local/bin/pseye-reset
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="1415", ATTR{idProduct}=="2000", GROUP="wheel", MODE="0660", ATTR{power/control}="on", RUN+="${pkgs.coreutils}/bin/chgrp wheel /sys%p/authorized", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/authorized"
  '';
  systemd.user.services.udiskie = {
    description = "Automounter for removable media (udiskie)";
    wantedBy = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.udiskie}/bin/udiskie --automount --notify --no-tray";
      Restart = "on-failure";
      RestartSec = 3;
    };
  };

  # Skompresowany swap w RAM (priorytet wyższy niż swap na NVMe)
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
    priority = 100;
  };

  # Sieć TCP BBR + optymalizacja swappiness pod zram
  boot.kernelModules = [ "tcp_bbr" ];
  boot.kernel.sysctl = {
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "vm.swappiness" = 10;
  };

  # Kernel Zen (prebuilt w cache.nixos.org – niższe opóźnienia pod obciążeniem i lepsze 1% low w grach)
  boot.kernelPackages = pkgs.linuxPackages_zen;

  # Profil wydajności CPU (i7-4790K / intel_cpufreq nie eksponuje 'performance' w power-profiles-daemon)
  powerManagement.cpuFreqGovernor = "performance";

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    MOZ_ENABLE_WAYLAND = "1";
  };

  # Automatyczne czyszczenie starych generacji i deduplikacja /nix/store
  nix.settings.auto-optimise-store = true;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    persistent = true;
    options = "--delete-older-than 14d";
  };

  # Limit rozmiaru logów systemowych journald
  services.journald.settings.Journal = {
    SystemMaxUse = "300M";
  };
}
