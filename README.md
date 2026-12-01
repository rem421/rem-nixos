# rem-nixos

Deklaratywna konfiguracja **NixOS (Flakes)** + **Ryoku (Niri / Hyprland)**, NVIDIA, Zen Browser, Spicetify, Craftapps, ROS 2 oraz Antigravity.

Całe środowisko opiera się na trzech repozytoriach:
- **`rem-nixos`** (`/etc/nixos`) — system, pakiety, moduły NixOS
- **`my-scripts`** (`~/my-scripts`) — skrypty (`update-colors.sh`, `rpivnc`), instalator `mpv-anime-build` oraz serwisy `systemd` (`mpv-colors.path`, `seanime.service`)
- **`dotfiles`** (`~/dotfiles`) — konfiguracje użytkownika (Niri, Hyprland, Ryoku `user_edits` + `rices`, snippety Obsidiana, Zen Browser `chrome/`, Zed, VS Code, Neovim, shell, Fastfetch, OpenRGB, Seanime)

---

## Odtworzenie całego środowiska od zera

### 1. Postawienie systemu NixOS
Na świeżym NixOS skopiuj najpierw swoje wygenerowane `hardware-configuration.nix`, sklonuj repo do `/etc/nixos`, podmień `hardware-configuration.nix` (jeśli to inna maszyna) i przebuduj system:

```bash
cp /etc/nixos/hardware-configuration.nix /tmp/hardware-configuration.nix
sudo rm -rf /etc/nixos
sudo git clone https://github.com/rem421/rem-nixos.git /etc/nixos
sudo chown -R "$USER":users /etc/nixos
# Odkomentuj poniższą linijkę, jeśli stawiasz system na INNYM sprzęcie:
# cp /tmp/hardware-configuration.nix /etc/nixos/hardware-configuration.nix

sudo nixos-rebuild switch --flake /etc/nixos#rem-nixos
reboot
```

### 2. Jedno polecenie: Dotfiles + `my-scripts` (One-Click Restore)
Po restarcie i zalogowaniu do pulpitu odpal **jedną komendę**:

```bash
git clone https://github.com/rem421/dotfiles.git ~/dotfiles && ~/dotfiles/install.sh --all
```

Co dokładnie robi `install.sh --all`:
1. Przywraca konfiguracje **Niri / Hyprland**, **Ryoku** (`user_edits`, zapisane `rices`, ustawienia pulpitu), **shella** (`.zshrc`, `.gitconfig`, `starship.toml`), **Zed / VS Code / Neovim**, **Fastfetch**, **OpenRGB**, **Seanime**, **Zen Browser** (`chrome/`) oraz snippety **Obsidiana** (`encore-fix`, `zen-sidebar`).
2. Klonuje [rem421/my-scripts](https://github.com/rem421/my-scripts) do `~/my-scripts` i uruchamia `install.sh` (pobiera `mpv-anime-build`, instaluje i uruchamia `mpv-colors.path` + `seanime.service`).
3. Tworzy symlinki w `~/.local/bin/` (`update-colors.sh`, `rpivnc`) i odpala pierwszą synchronizację kolorów Ryoku dla **MPV** i **Obsidiana**.

### 3. (Tylko na zupełnie świeżym systemie) Zen Browser i Obsidian
Jeśli Zen Browser lub Obsidian nie były jeszcze ani razu otwarte przed krokiem 2:
1. Otwórz raz **Zen Browser** (utworzy nowy profil w `~/.config/zen/`).
2. Otwórz **Obsidiana** i podepnij swoje vaulty.
3. Odpal jeszcze raz:
   ```bash
   ~/dotfiles/install.sh && systemctl --user start mpv-colors.service
   ```
   Skrypt automatycznie wykryje nowy profil Zen i wszystkie vaulty Obsidiana, dogra wygląd (`chrome/`, `encore-fix.css`, `zen-sidebar.css`) oraz wygeneruje live-kolory `ryoku-colors.css`.

---

## Codzienny backup zmian

```bash
# 1. Aktualizacja dotfiles z systemu
cd ~/dotfiles && ./sync.sh && git add -A && git commit -m "Sync dotfiles" && git push

# 2. Aktualizacja skryptów (jeśli były edytowane)
cd ~/my-scripts && git add -A && git commit -m "Update scripts" && git push

# 3. Aktualizacja NixOS
cd /etc/nixos && git add -A && git commit -m "Update NixOS config" && git push
```
