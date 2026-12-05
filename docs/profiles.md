# RaspOS Profiles

Profiles layer cleanly from `MIN` -> `TUI` -> `DESKTOP`. Package lists live in [profiles/](../profiles/).

## 1. `MIN` — Minimal Core OS

Goal: smallest idle RAM (~25–40 MB) and smallest disk footprint (~120–180 MB) with nothing extra installed.

- **Packages:** `alpine-base`, `linux-rpi`, `raspberrypi-bootloader`, `linux-firmware-brcm`, `e2fsprogs`, `e2fsprogs-extra` (when auto-resize is enabled), `parted` (when auto-resize is enabled), `zram-init`, `tzdata`, `ca-certificates`, plus selected SSH (`dropbear` default) and optional `wpa_supplicant` + `dhcpcd` when Wi-Fi is configured.
- **OpenRC services:** `devfs`, `dmesg`, `mdev`, `hwdrivers`, `modules`, `sysctl`, `hostname`, `bootmisc`, `syslog` (RAM ring buffer), `networking`, `zram-init`, `ntpd` (BusyBox), SSH (`dropbear` or `sshd`), and `local` (if first-boot resize enabled).
- **UI:** None (headless / serial / SSH).

## 2. `TUI` — 100% CLI Environment

Goal: complete terminal-first system with modern CLI/TUI tooling and zero GUI overhead (~35–55 MB idle RAM).

- **Inherits:** everything in `MIN`.
- **Adds:**
  - Shell & escalation: `bash`, `doas`, `openssh-client`
  - Editor & terminal multiplexer: `neovim`, `tmux`
  - Dev & file utilities: `git`, `curl`, `ripgrep`, `fd`, `fzf`, `jq`, `rsync`, `tree`, `unzip`, `htop`, `btop`
  - Disk & network tools: `lsblk`, `parted`, `e2fsprogs-extra`, `iproute2`, `bind-tools`
  - On-device addon installer: `/usr/local/bin/raspos-apps` (installs any [addons](addons.md) pack on demand)

## 3. `DESKTOP` — Omarchy-Inspired Wayland Tiling UI

Goal: lightweight, keyboard-driven tiling Wayland desktop modeled after Omarchy's clean workflow, tuned to stay usable on Raspberry Pi 3/4/5.

- **Inherits:** everything in `MIN` and `TUI`.
- **Adds:**
  - Graphics & compositor: `hyprland`, `xwayland`, `mesa-dri-gallium`, `mesa-egl`, `mesa-vulkan-broadcom`, `xdg-desktop-portal-hyprland`, `xdg-user-dirs`
  - Device, session & seat: `eudev`, `dbus`, `elogind`, `elogind-openrc`, `polkit-elogind`, `polkit-openrc`, `greetd`, `greetd-tuigreet`
  - Omarchy-style desktop apps: `foot` (terminal), `waybar` (status bar), `fuzzel` (app launcher), `mako` (notifications), `swaybg` (wallpaper), `swaylock` (lockscreen), `grim`, `slurp`, `wl-clipboard`, `brightnessctl`
  - Audio & fonts: `pipewire`, `pipewire-openrc`, `pipewire-pulse`, `wireplumber`, `wireplumber-openrc`, `font-jetbrains-mono-nerd`
- **Default Keybindings** (seeded in `/etc/skel/.config/hypr/hyprland.conf` and user home):
  - `Super + Return`: Launch terminal (`foot`)
  - `Super + Space`: App launcher (`fuzzel`)
  - `Super + W`: Close active window
  - `Super + F`: Toggle fullscreen
  - `Super + V`: Toggle floating
  - `Super + 1..9`: Switch workspace
  - `Super + Shift + 1..9`: Move window to workspace
  - `Super + H/J/K/L` (or arrow keys): Focus window
  - `Super + Shift + S`: Area screenshot (`grim` + `slurp` -> clipboard)
  - `Super + Escape`: Lock screen (`swaylock`)
