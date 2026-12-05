# RaspOS Agent Build Prompt

Use this prompt when asking an AI coding agent to build or customize a unified **Raspberry Pi 3 / 4 / 5 (`aarch64`)** RaspOS image.

## Instructions for the Agent

1. **Do NOT ask the user to edit this file.**
2. **Ask the user which options they want** before running `./build.sh` (show the available choices below, with **Option 1: Alpine Linux `edge` (`musl` + OpenRC + `apk`)** as the recommended default).
3. First preview with `./build.sh --non-interactive --dry-run ...` to confirm resolved packages and boot files.
4. Then run the build with `sudo ./build.sh --non-interactive ...` (or instruct the user to run it if root/network/binfmt is required).
5. Remind the user to check the target device with `lsblk` before flashing with `dd`.

## Options to Ask the User

### 1. Image Profile (`--profile`)
- `min` *(default)*: Bare core OS, minimal idle RAM (~25–40 MB) and minimal storage (~120–180 MB), nothing extra.
- `tui`: 100% CLI environment (`bash`, `doas`, `neovim`, `tmux`, `git`, `ripgrep`, `fd`, `fzf`, `btop`, disk/network tools, `raspos-apps`).
- `desktop`: Omarchy-inspired Hyprland tiling Wayland UI (`hyprland`, `foot`, `waybar`, `fuzzel`, `mako`, `swaylock`, `pipewire`, `greetd`).

### 2. Optional `awesome-raspberry-pi` Addon Packs (`--addons`)
Ask if they want any packs preinstalled (multi-select, comma-separated, `all`, or `none` *(default)*):
- `docker`: `docker`, `docker-cli-compose`
- `podman`: `podman`
- `vpn`: `wireguard-tools`, `tailscale`
- `router`: `hostapd`, `dnsmasq`, `iptables`
- `nas`: `samba`, `nfs-utils`, `smartmontools`, `btrfs-progs`
- `iot`: `mosquitto`, `i2c-tools`, `libgpiod`, `python3`, `py3-pip`
- `monitoring`: `prometheus-node-exporter`, `lm-sensors`, `stress-ng`
- `audio`: `mpd`, `mpc`, `alsa-utils`, `shairport-sync`
- `media`: `kodi`, `ffmpeg`, `v4l-utils`

### 3. Access, Network & System Options
- **SSH (`--ssh`)**: `dropbear` *(default)* | `openssh` | `none`
- **Wi-Fi (`--wifi-ssid`, `--wifi-psk`)**: optional SSID and passphrase (default: Ethernet DHCP only)
- **Identity (`--hostname`, `--username`, `--password`, `--timezone`, `--keymap`)**: defaults `raspos`, `pi`, `raspos`, `UTC`, `us`
- **Alpine Repo (`--branch`, `--testing`)**: defaults `edge`, `testing=false`
- **Storage & Memory (`--zram`, `--auto-resize`, `--boot-size`, `--root-extra-mb`, `--compress`)**: defaults `zram=true`, `auto-resize=true`, `128` MiB boot, `128` MiB root extra, compression `none` (`zstd` | `xz` | `none`)
- **Extra Packages (`--extra-packages`)**: optional space- or comma-separated Alpine packages
- **Tmux Autostart (`--tmux-autostart`)**: `true` | `false` *(default `false`)* — auto-attach/create `tmux` session on SSH and TTY login (installs `tmux` automatically)
