{ pkgs, ... }:

{
  # 1. Rozpoznawanie nazwy rpi5 w sieci lokalnej (mDNS + stały wpis w /etc/hosts dla routerów ZTE)
  services.avahi = {
    enable = true;
    nssmdns4 = true;
  };
  networking.hosts = {
    "192.168.1.106" = [ "rpi5" ];
  };

  # 2. Firewall – przepuszczenie ruchu ROS 2 (DDS UDP/multicast) na kablu LAN
  networking.firewall.trustedInterfaces = [ "enp3s0" ];

  # 3. Podman + NVIDIA dla Distroboxa (płynne działanie RViz2 na GPU)
  virtualisation.podman.enable = true;
  hardware.nvidia-container-toolkit.enable = true;

  # 4. Narzędzia: Distrobox (ROS 2), rsync (wysyłka kodu na RPi5), rpi-imager (karta SD), tigervnc/remmina (VNC/RDP do RPi)
  environment.systemPackages = with pkgs; [
    distrobox
    rsync
    rpi-imager
    tigervnc
    remmina
  ];
}
