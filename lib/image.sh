#!/usr/bin/env bash
# Boot file generation and raw Raspberry Pi disk image assembly.

generate_config_txt() {
  cat <<'EOF'
# RaspOS unified Raspberry Pi 3 / 4 / 5 boot configuration
# Custom settings live in usercfg.txt so apk upgrades to raspberrypi-bootloader preserve them.
kernel=vmlinuz-rpi
initramfs initramfs-rpi followkernel
arm_64bit=1
include usercfg.txt
EOF
}

generate_usercfg_txt() {
  cat <<'EOF'
# RaspOS unified Raspberry Pi 3 / 4 / 5 overrides
[all]
enable_uart=1
EOF

  if [[ "$PROFILE" == "desktop" ]]; then
    cat <<'EOF'
dtoverlay=vc4-kms-v3d
max_framebuffers=2

[pi3]
gpu_mem=64

[pi4]
arm_boost=1

[pi5]
EOF
  else
    cat <<'EOF'
[pi3]
gpu_mem=32

[pi4]
arm_boost=1

[pi5]
EOF
  fi
}

generate_cmdline_txt() {
  printf 'root=UUID=%s rootfstype=ext4 rw rootwait modules=sd-mod,usb-storage,nvme,ext4 console=serial0,115200 console=tty1\n' "$ROOT_UUID"
}

write_boot_configs() {
  local boot_dir="$1"
  generate_config_txt > "${boot_dir}/config.txt"
  generate_usercfg_txt > "${boot_dir}/usercfg.txt"
  generate_cmdline_txt > "${boot_dir}/cmdline.txt"
}

copy_boot_files() {
  local src="$1" dst="$2"
  # Drop directory symlinks (such as Alpine's cyclic /boot/boot -> .) and broken symlinks before FAT32 copy
  find "$src" -type l \( -xtype d -o -xtype l \) -delete 2>/dev/null || true
  cp -rL --no-preserve=ownership,mode "${src}/." "${dst}/"
}

compress_image() {
  local img_path="$1"
  local final_path="$img_path"

  case "$COMPRESS" in
    zstd)
      log "Compressing image with zstd..."
      zstd -T0 -19 -f --rm "$img_path"
      final_path="${img_path}.zst"
      ;;
    xz)
      log "Compressing image with xz..."
      xz -T0 -6 -f "$img_path"
      final_path="${img_path}.xz"
      ;;
    none) ;;
  esac

  sha256sum "$final_path" > "${final_path}.sha256"
  log "Image ready: ${final_path}"
  log "Checksum   : ${final_path}.sha256"
}

assemble_disk_image() {
  local rootfs="$1" mnt_dir="$2"
  local img_name="raspos-${PROFILE}-${ALPINE_BRANCH}-aarch64.img"
  local img_path="${OUTPUT_DIR}/${img_name}"
  local root_used_mb root_size_mb total_mb boot_sectors

  mkdir -p "$OUTPUT_DIR" "$mnt_dir"

  root_used_mb="$(du -sm "$rootfs" | awk '{print $1}')"
  root_size_mb=$((root_used_mb + ROOT_EXTRA_MB))
  total_mb=$((BOOT_SIZE_MB + root_size_mb + 16))
  boot_sectors=$((BOOT_SIZE_MB * 2048))

  log "Creating ${total_mb} MiB image (${BOOT_SIZE_MB} MiB boot + ${root_size_mb} MiB root)..."
  rm -f "$img_path" "${img_path}.zst" "${img_path}.xz" "${img_path}"*.sha256
  truncate -s "${total_mb}M" "$img_path"

  sfdisk "$img_path" <<EOF
label: dos
label-id: 0x${DISK_ID}
unit: sectors

start=2048, size=${boot_sectors}, type=c, bootable
type=83
EOF

  LOOP_DEV="$(losetup --find --show --partscan "$img_path")"
  if [[ ! -b "${LOOP_DEV}p1" ]]; then
    partprobe "$LOOP_DEV" 2>/dev/null || true
    sleep 1
  fi
  [[ -b "${LOOP_DEV}p1" && -b "${LOOP_DEV}p2" ]] || die "Partition devices did not appear on ${LOOP_DEV}"

  mkfs.vfat -F 32 -i "$DISK_ID" -n RASPOS_BOOT "${LOOP_DEV}p1" >/dev/null
  mkfs.ext4 -F -m 1 -U "$ROOT_UUID" -L RASPOS_ROOT "${LOOP_DEV}p2" >/dev/null

  mount "${LOOP_DEV}p2" "$mnt_dir"
  ROOT_MOUNTED="true"

  log "Copying rootfs to ext4 partition..."
  tar -C "$rootfs" --exclude='./boot/*' -cf - . | tar -C "$mnt_dir" -xf -
  mkdir -p "${mnt_dir}/boot"

  mount "${LOOP_DEV}p1" "${mnt_dir}/boot"
  BOOT_MOUNTED="true"

  log "Populating FAT32 boot partition for Pi 3 / 4 / 5..."
  copy_boot_files "${rootfs}/boot" "${mnt_dir}/boot"
  write_boot_configs "${mnt_dir}/boot"

  sync
  umount "${mnt_dir}/boot"
  BOOT_MOUNTED="false"
  umount "$mnt_dir"
  ROOT_MOUNTED="false"

  losetup -d "$LOOP_DEV"
  LOOP_DEV=""

  compress_image "$img_path"
}
