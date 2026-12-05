# RaspOS Build Requirements (`prompt.md`)

Edit the values under **Configuration** below to customize your unified **Raspberry Pi 3 / 4 / 5 (`aarch64`)** image, then run:

```bash
sudo ./build.sh
```

Defaults follow **Option 1: Alpine Linux `edge` (`musl` + OpenRC + `apk`)**. Any CLI flag passed to `./build.sh` (for example `--profile desktop`) overrides the value in this file.

## Goals

- Unified single `.img` that boots Raspberry Pi 3, 4, and 5 (`aarch64`, `PARTUUID` root).
- Minimal idle RAM (`musl`, OpenRC, `zram`, in-memory `syslogd`, `dropbear` SSH).
- Minimal storage (`apk` excludes `-doc`/`-dev`, `ext4 -m 1`, tight rootfs sizing).
- Latest rolling `edge` software with `apk update && apk upgrade -a` on the device.

## Profiles

- `min`: Bare core OS only. Nothing extra installed.
- `tui`: 100% CLI environment with essential terminal, git, editor, and disk/network tools.
- `desktop`: Omarchy-inspired tiling Wayland UI (`hyprland`, `foot`, `waybar`, `fuzzel`, `mako`, `greetd`).

## Configuration

- profile: min
- branch: edge
- mirror: https://dl-cdn.alpinelinux.org/alpine
- testing: false
- hostname: raspos
- username: pi
- password: raspos
- timezone: UTC
- keymap: us
- ssh: dropbear
- wifi_ssid: ""
- wifi_psk: ""
- zram: true
- auto_resize: true
- boot_size_mb: 128
- root_extra_mb: 128
- compress: none
- output_dir: out
- addons: ""
- extra_packages: ""

## Field Reference

- `profile`: `min` | `tui` | `desktop`
- `branch`: Alpine branch (`edge` recommended for latest software)
- `mirror`: Alpine mirror base URL
- `testing`: `true` | `false` — enable `edge/testing` repository
- `hostname`: device hostname
- `username`: non-root admin user (in `wheel`; also `seat`/`video`/`audio`/`input` on `desktop`)
- `password`: initial password for `username` and `root`
- `timezone`: zoneinfo name (e.g. `UTC`, `Asia/Kolkata`, `America/New_York`)
- `keymap`: keyboard layout (e.g. `us`)
- `ssh`: `dropbear` | `openssh` | `none`
- `wifi_ssid`: Wi-Fi network name (leave `""` to skip Wi-Fi setup)
- `wifi_psk`: Wi-Fi passphrase (used only when `wifi_ssid` is set)
- `zram`: `true` | `false` — compressed RAM swap (50% of physical RAM)
- `auto_resize`: `true` | `false` — expand root partition to fill drive on first boot
- `boot_size_mb`: FAT32 `/boot` partition size in MiB
- `root_extra_mb`: extra `ext4` headroom in MiB above rootfs size
- `compress`: `none` | `zstd` | `xz`
- `output_dir`: directory for generated `.img` and `.sha256` files
- `addons`: optional comma- or space-separated [awesome-raspberry-pi](https://github.com/thibmaek/awesome-raspberry-pi) software packs (`docker`, `podman`, `vpn`, `router`, `nas`, `iot`, `monitoring`, `audio`, `media`, or `all`; leave `""` to keep `min` minimal)
- `extra_packages`: optional space- or comma-separated Alpine packages added on top of the selected profile
