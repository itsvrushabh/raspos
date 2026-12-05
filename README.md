# RaspOS

Minimal, bleeding-edge (`edge`), unified `aarch64` Linux image builder for **Raspberry Pi 3, 4, and 5**, powered by **Alpine Linux `edge` (`musl` + OpenRC + `apk`)**.

## Goals

1. **Minimal idle RAM:** `musl` libc, BusyBox, OpenRC, in-memory `syslogd`, `zram` compressed swap, and `dropbear` SSH (default) keep `MIN` around ~25–40 MB idle RAM.
2. **Minimal storage footprint:** `apk` excludes `-doc` and `-dev` packages by default, `ext4` uses 1% reserved blocks (`-m 1`), and images ship tightly sized with optional first-boot auto-resize.
3. **Bleeding-edge software:** Built directly from Alpine `edge` (`main` + `community`, with optional `testing`) so kernels, Mesa, Neovim, and Wayland/Hyprland track latest upstream releases.
4. **One unified Pi 3 / 4 / 5 image:** Uses Alpine's unified `linux-rpi` kernel, `raspberrypi-bootloader`, `linux-firmware-brcm`, and `PARTUUID` boot targeting across SD card, USB, and Pi 5 NVMe.

## Profiles

| Profile | Purpose | Default SSH | Display / UI |
| :--- | :--- | :--- | :--- |
| `MIN` | Bare core OS, nothing extra | `dropbear` | None (headless) |
| `TUI` | 100% CLI + essential terminal/dev tools | `dropbear` | None (TTY / SSH) |
| `DESKTOP` | Omarchy-inspired tiling Wayland desktop | `dropbear` | `hyprland` + `foot` + `waybar` + `fuzzel` |

See [docs/profiles.md](docs/profiles.md) for full package lists and keybindings, [docs/addons.md](docs/addons.md) for optional `awesome-raspberry-pi` software packs (`docker`, `vpn`, `nas`, `iot`, `monitoring`, `audio`, `media`, `router`, `podman`), and [docs/architecture.md](docs/architecture.md) for boot, partition, and memory design.

## Host Prerequisites

Run on Linux (`x86_64` or `aarch64`) with root privileges (`sudo`) for `chroot` and loop-mounting images:

- `bash`, `curl`, `tar`, `gzip`, `sha256sum`
- `sfdisk` (`util-linux`), `losetup`, `dosfstools` (`mkfs.vfat`), `e2fsprogs` (`mkfs.ext4`)
- On `x86_64` hosts: `qemu-aarch64-static` + kernel `binfmt_misc` registration (e.g., `qemu-user-static-binfmt` on Arch/Omarchy, `qemu-user-static` + `binfmt-support` on Debian/Ubuntu)
- Optional compression: `zstd` or `xz`

## Usage

Run interactively in your terminal (lists available profiles and `awesome-raspberry-pi` addons, pre-filled with Option 1 Alpine `edge` defaults — press `Enter` to accept any default):

```bash
sudo ./build.sh
```

Or use [prompt.md](prompt.md) with an AI coding agent so it asks your options in chat and runs the build non-interactively:

```bash
sudo ./build.sh -y \
  --profile desktop \
  --addons docker,vpn \
  --hostname raspos-desk \
  --username pi \
  --password raspos \
  --wifi-ssid MyNetwork \
  --wifi-psk MySecret \
  --compress zstd
```

Preview resolved configuration, package list, and boot files without root or network:

```bash
./build.sh -y --dry-run --profile tui
```

Run `./build.sh --help` for all options.

## Flashing

After building (e.g., `out/raspos-min-edge-aarch64.img`):

```bash
# Uncompressed .img
sudo dd if=out/raspos-min-edge-aarch64.img of=/dev/sdX bs=4M conv=fsync status=progress

# Zstd-compressed .img.zst
zstdcat out/raspos-min-edge-aarch64.img.zst | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress
```

Replace `/dev/sdX` with your target SD card, USB SSD, or NVMe device.

## Keeping Software on Edge

On the booted Pi:

```sh
apk update && apk upgrade -a
```

Because `/boot` (FAT32) is mounted in `/etc/fstab`, kernel (`linux-rpi`) and bootloader (`raspberrypi-bootloader`) upgrades update the boot partition directly.
