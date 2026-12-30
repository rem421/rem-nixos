<div align="center">

# rem-nixos

**Deklaratywna konfiguracja NixOS (Flakes) + Ryoku (Niri / Hyprland)**

![NixOS](https://img.shields.io/badge/NixOS-unstable-5277C3?style=flat-square&logo=nixos&logoColor=white)
![Flakes](https://img.shields.io/badge/Nix-Flakes-7EBAE4?style=flat-square&logo=nixos&logoColor=white)
![WM](https://img.shields.io/badge/WM-Niri%20%7C%20Hyprland-89B4FA?style=flat-square)
![Shell](https://img.shields.io/badge/Desktop-Ryoku-CBA6F7?style=flat-square)

</div>

---

## Architektura środowiska (3 repozytoria)

Cały system jest podzielony na trzy niezależne, wzajemnie spięte repozytoria — dzięki temu pełne odtworzenie stanowiska po formacie sprowadza się do przebudowania NixOS i **jednej komendy** dla przestrzeni użytkownika:

| Repozytorium | Lokalizacja | Odpowiedzialność |
| :--- | :--- | :--- |
| **[`rem-nixos`](https://github.com/rem421/rem-nixos)** *(to repo)* | `/etc/nixos` | System operacyjny, pakiety, sterowniki NVIDIA, Flakes, ROS 2 / Podman, LaTeX, Ryoku |
| **[`my-scripts`](https://github.com/rem421/my-scripts)** | `~/my-scripts` | Własne narzędzia CLI, daemon kolorów Ryoku → MPV & Obsidian, on-demand launcher Seanime, `rpivnc`, `niri-resize-width` |
| **[`dotfiles`](https://github.com/rem421/dotfiles)** | `~/dotfiles` | Konfiguracje użytkownika: Niri/Hyprland, Ryoku `rices` + `user_edits`, snippety Obsidiana, Zen `chrome/`, edytory, shell, skille AI |

---

## Struktura modułów

Diagram zależności Flake → `configuration.nix` → `modules/*.nix` (aktualizowany automatycznie przez `update-repo-mermaid` oraz GitHub Actions):

<!-- MERMAID:STRUCTURE:START -->
```mermaid
flowchart LR
  flake["flake.nix + flake.lock"]
  cfg["configuration.nix"]
  hw["hardware-configuration.nix"]
  flake --> cfg
  cfg --> hw
  subgraph mods["modules/ (declarative NixOS)"]
    nix_latex["latex.nix"]
    nix_mpv_trt["mpv-trt.nix"]
    nix_nvidia["nvidia.nix"]
    nix_pkgs["pkgs.nix"]
    nix_ros2_rpi["ros2-rpi.nix"]
    nix_ryoku["ryoku.nix"]
    nix_system_configuration["system-configuration.nix"]
    nix_user["user.nix"]
    nix_vcclient["vcclient.nix"]
    nix_vscode["vscode.nix"]
  end
  cfg --> nix_latex
  cfg --> nix_mpv_trt
  cfg --> nix_nvidia
  cfg --> nix_pkgs
  cfg --> nix_ros2_rpi
  cfg --> nix_ryoku
  cfg --> nix_system_configuration
  cfg --> nix_user
  cfg --> nix_vcclient
  cfg --> nix_vscode
```
<!-- MERMAID:STRUCTURE:END -->

```text
/etc/nixos/
├── flake.nix                      # Inputs: nixpkgs-unstable, ryoku, zen-browser, sls-steam,
│                                  #         hermes, spicetify-nix, nix-craftapps, antigravity-nix
├── flake.lock                     # Zablokowane rewizje zależności
├── configuration.nix              # Główny punkt wejścia i importy modułów
├── hardware-configuration.nix     # Wygenerowana konfiguracja sprzętowa maszyny
└── modules/
    ├── ryoku.nix                  # Środowisko graficzne Ryoku + aplikacje opcjonalne
    ├── nvidia.nix                 # Sterowniki NVIDIA (modesetting, 32-bit graphics)
    ├── system-configuration.nix   # GRUB EFI, hostname (rem-nixos), NetworkManager, strefa/locale
    ├── user.nix                   # Użytkownik `rem`, Zsh, CoolerControl, ~/.local/bin w PATH, Zen
    ├── pkgs.nix                   # Pakiety systemowe (Neovim, Zed, CLI, narzędzia)
    ├── vscode.nix                 # VS Code z wtyczkami (Nix, C/C++, CMake) + toolchain C++
    ├── latex.nix                  # TeX Live z polskimi pakietami, minted, algorithm2e (AGH)
    ├── mpv-trt.nix                # Real-time TensorRT 11.5 AI Upscaling dla MPV (VapourSynth, vs-mlrt, AnimeJaNai V3.1/AniSD/ArtCNN)
    ├── ros2-rpi.nix               # Avahi/mDNS + static host `rpi5`, firewall LAN, Podman + NVIDIA dla Distrobox/RViz2
    └── vcclient.nix               # Realtime RVC AI Voice Changer (deiteris/voice-changer, CUDA 12, PipeWire JACK virtual mic)
```

---

## Odtworzenie całego środowiska od zera (One-Click Restore)

### Krok 1 — Postawienie systemu NixOS

> [!IMPORTANT]
> Jeśli stawiasz system na **innym komputerze**, zachowaj wygenerowany podczas instalacji `hardware-configuration.nix` i podmień go przed `nixos-rebuild`.

```bash
cp /etc/nixos/hardware-configuration.nix /tmp/hardware-configuration.nix
sudo rm -rf /etc/nixos
sudo git clone https://github.com/rem421/rem-nixos.git /etc/nixos
sudo chown -R "$USER":users /etc/nixos

# Odkomentuj poniższą linię tylko na nowym/innym sprzęcie:
# cp /tmp/hardware-configuration.nix /etc/nixos/hardware-configuration.nix

sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos
reboot
```

### Krok 2 — Jedno polecenie: Dotfiles + `my-scripts`

Po restarcie i zalogowaniu do pulpitu odpal **jedną komendę**:

```bash
git clone https://github.com/rem421/dotfiles.git ~/dotfiles && ~/dotfiles/install.sh --all
```

Co dokładnie wykonuje `install.sh --all`:
1. Odtwarza konfiguracje **Niri / Hyprland**, **Ryoku** (`user_edits`, zapisane `rices`, ustawienia pulpitu), **shella**, **Zed / VS Code / Neovim**, **Fastfetch**, **OpenRGB**, **Seanime**, **Zen Browser** (`chrome/`), snippety **Obsidiana** oraz globalne skille **Antigravity**.
2. Klonuje [`rem421/my-scripts`](https://github.com/rem421/my-scripts) do `~/my-scripts` i uruchamia instalator (`mpv-anime-build`, launchery `.desktop`, serwisy `systemd`: `mpv-colors.path`, on-demand `seanime.service`).
3. Tworzy symlinki w `~/.local/bin/` i odpala pierwszą synchronizację kolorów Ryoku dla **MPV** i **Obsidiana**.

### Krok 3 — Pierwsze uruchomienie Zen Browsera i Obsidiana *(tylko na czystym systemie)*

Jeśli Zen Browser lub Obsidian nie były jeszcze ani razu otwarte przed krokiem 2:
1. Otwórz raz **Zen Browser** (wygeneruje nowy katalog profilu w `~/.config/zen/`).
2. Otwórz **Obsidiana** i podepnij swoje vaulty.
3. Odpal jeszcze raz:
   ```bash
   ~/dotfiles/install.sh && systemctl --user start mpv-colors.service
   ```
   Skrypt automatycznie wykryje nowy profil Zen oraz wszystkie vaulty Obsidiana, dogra wygląd i wygeneruje live-kolory.

---

## Ściągawka codziennych komend

```bash
# Przebudowanie systemu po zmianie w /etc/nixos
sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos

# Aktualizacja flake.lock (wszystkie inputy)
cd /etc/nixos && nix flake update && sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos

# Czyszczenie starych generacji (starszych niż 14 dni)
sudo nix-collect-garbage --delete-older-than 14d

# Pełny backup zmian ze wszystkich 3 repozytoriów
cd ~/dotfiles && ./sync.sh && git add -A && git commit -m "Sync dotfiles" && git push
cd ~/my-scripts && git add -A && git commit -m "Update scripts" && git push
cd /etc/nixos && git add -A && git commit -m "Update NixOS config" && git push
```
