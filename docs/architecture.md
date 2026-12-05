# RaspOS Architecture

## 1. Base System (Option 1 Defaults)

- **Distribution:** Alpine Linux `edge` (`aarch64`)
- **C library:** `musl`
- **Init system:** OpenRC
- **Package manager:** `apk` (`main` + `community`, optional `testing`)
- **Kernel & Firmware:** `linux-rpi`, `raspberrypi-bootloader`, `linux-firmware-brcm`

`apk` splits documentation (`-doc`), headers (`-dev`), and translations (`-lang`) into separate packages. Leaving them uninstalled keeps both image size and runtime disk usage minimal without manual post-install stripping hacks.

## 2. Unified Pi 3 / 4 / 5 Boot Design

One `.img` boots Raspberry Pi 3, 4, and 5 using an MBR (DOS) partition layout with generated FAT32 (`DISK_ID`) and ext4 (`ROOT_UUID`) filesystem UUIDs:

1. **Partition 1 — Boot (`FAT32`, default `128 MiB`, label `RASPOS_BOOT`, bootable):**
   - Mounted at `/boot` in `/etc/fstab` (`UUID=<XXXX-XXXX>`).
   - Holds VideoCore firmware (`bootcode.bin`, `start*.elf`, `fixup*.dat`), unified `vmlinuz-rpi`, `initramfs-rpi`, all model DTBs (`bcm2710-rpi-3-*.dtb`, `bcm2711-rpi-4-*.dtb`, `bcm2712-rpi-5-b.dtb`), `overlays/`, `config.txt`, `cmdline.txt`, and `usercfg.txt`.
   - `config.txt` enables `arm_64bit=1`, `kernel=vmlinuz-rpi`, `initramfs initramfs-rpi followkernel`, and `include usercfg.txt` (where per-board `[pi3]`/`[pi4]`/`[pi5]` overrides live safely across `apk` upgrades).
   - `cmdline.txt` boots persistent `ext4` root via `root=UUID=<ROOT_UUID> rootfstype=ext4 rw rootwait` (supported natively by Alpine `initramfs-rpi` `nlplug-findfs` and BusyBox `mount`) so SD (`/dev/mmcblk0`), USB (`/dev/sda`), and Pi 5 NVMe (`/dev/nvme0n1`) all resolve identically.
2. **Partition 2 — Root (`ext4`, label `RASPOS_ROOT`, `-m 1`):**
   - Mounted at `/` (`UUID=<ROOT_UUID>`, `noatime`).
   - Sized tightly around actual rootfs usage plus configurable headroom (`--root-extra-mb`, default `128 MiB`).
   - Optional first-boot auto-resize (`raspos-resize` OpenRC `local.d` one-shot script) expands Partition 2 to fill the SD/USB/NVMe drive on initial boot.

`/etc/mkinitfs/mkinitfs.conf` enables `base ext4 mmc usb nvme scsi` so `initramfs-rpi` includes drivers for SD, USB, and Pi 5 NVMe root devices.

## 3. Idle RAM & Storage Optimizations

- **ZRAM swap:** `zram-init` creates compressed RAM swap (`zstd`, 50% of physical RAM by default) to protect 1 GB Pi 3 boards from OOM without SD wear.
- **In-memory syslog:** BusyBox `syslogd` runs with `-C128` (128 KiB circular RAM buffer) instead of writing `/var/log/messages` continuously to flash.
- **Minimal `/var/cache/apk`:** Build cleans `var/cache/apk/*` before packing the image.
- **SSH choice:** Defaults to `dropbear` (~1–2 MB RAM, tiny binary), with runtime option for `openssh` or `none`.
- **GPU memory split:** `MIN` and `TUI` set `gpu_mem=32` under `[pi3]` in `usercfg.txt` to maximize RAM available to Linux. `DESKTOP` enables `dtoverlay=vc4-kms-v3d` (which uses Linux CMA rather than legacy `gpu_mem`).

## 4. Interactive Wizard, AI Prompt & CLI Flags

`build.sh` lists available profiles and `addons/*.packages` at runtime and prompts for requirements with Option 1 (`Alpine Linux edge`) defaults:

- Profile (`min` / `tui` / `desktop`, default `min`)
- `awesome-raspberry-pi` addons (`docker`, `podman`, `vpn`, `router`, `nas`, `iot`, `monitoring`, `audio`, `media`, `all`, or `none`)
- Extra Alpine packages (`--extra-packages`) and optional SSH/TTY `tmux` autostart (`--tmux-autostart`)
- Alpine branch & mirror (`edge`, `https://dl-cdn.alpinelinux.org/alpine`, `testing` repo toggle)
- Hostname, admin username, password, timezone, keymap
- SSH server (`dropbear` / `openssh` / `none`, default `dropbear`)
- Optional Wi-Fi (`SSID` + `PSK`)
- ZRAM toggle, boot partition size, extra root padding, first-boot auto-resize, output compression (`none` / `zstd` / `xz`)

For scripted or AI-driven builds, pass `--non-interactive` (`-y`) with CLI flags. [prompt.md](../prompt.md) instructs AI agents to ask the user these options interactively before running `./build.sh -y ...`.

## 5. Build Pipeline

1. **Preflight:** Validate configuration and check host tools (`sfdisk`, `mkfs.vfat`, `mkfs.ext4`, `losetup`, `qemu-aarch64-static` + `binfmt_misc` on non-`aarch64` hosts).
2. **Bootstrap `apk.static`:** Fetch `APKINDEX.tar.gz` for the host architecture from the selected Alpine mirror/branch, download and extract `apk-tools-static` into the cache directory.
3. **Populate `aarch64` rootfs:** Bootstrap `alpine-keys` with `apk.static --arch aarch64 --initdb --allow-untrusted`, then install the layered profile and addon packages verified against `/etc/apk/keys`.
4. **Configure rootfs:** Apply `/etc/apk/repositories`, `mkinitfs.conf`, `/etc/fstab` (`PARTUUID`), hostname, timezone, user/group accounts, `doas` rule, networking, OpenRC services, and overlays (`common` + `desktop` dotfiles when `desktop` is selected). Rebuild `initramfs-rpi` inside chroot.
5. **Assemble disk image:** Create sparse `.img`, partition with `sfdisk` (`DISK_ID`), attach loop device, format FAT32 + ext4, copy `/boot/*` to Partition 1 (keeping rootfs `/boot` as empty mountpoint), write `config.txt` and `cmdline.txt`, copy rootfs to Partition 2, optionally compress, and write `.sha256`.
