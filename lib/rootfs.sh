#!/usr/bin/env bash
# Rootfs bootstrap and configuration for RaspOS (Alpine Linux edge aarch64).

generate_apk_repositories() {
  cat <<EOF
${ALPINE_MIRROR}/${ALPINE_BRANCH}/main
${ALPINE_MIRROR}/${ALPINE_BRANCH}/community
EOF
  if [[ "$ENABLE_TESTING" == "true" ]]; then
    printf '%s/%s/testing\n' "$ALPINE_MIRROR" "$ALPINE_BRANCH"
  fi
}

generate_fstab() {
  local boot_uuid
  boot_uuid="$(format_vfat_uuid "$DISK_ID")"
  cat <<EOF
UUID=${ROOT_UUID}  /      ext4  defaults,noatime          0  1
UUID=${boot_uuid}  /boot  vfat  defaults,noatime          0  2
tmpfs              /tmp   tmpfs defaults,nosuid,nodev     0  0
EOF
}

generate_interfaces() {
  cat <<'EOF'
auto lo
iface lo inet loopback

auto eth0
iface eth0 inet dhcp
EOF
  if [[ -n "$WIFI_SSID" ]]; then
    cat <<'EOF'

auto wlan0
iface wlan0 inet dhcp
EOF
  fi
}

fetch_apk_static() {
  local host_arch apk_bin index_tmp pkg_ver pkg_file pkg_tmp
  host_arch="$(uname -m)"
  case "$host_arch" in
    x86_64|aarch64) ;;
    *) die "Unsupported build host architecture: $host_arch" ;;
  esac

  apk_bin="${CACHE_DIR}/apk.static.${host_arch}"
  if [[ -x "$apk_bin" ]]; then
    printf '%s\n' "$apk_bin"
    return 0
  fi

  mkdir -p "$CACHE_DIR"
  index_tmp="${CACHE_DIR}/APKINDEX.${host_arch}.tar.gz"
  pkg_tmp="${CACHE_DIR}/apk-tools-static.apk"

  log "Fetching apk-tools-static index from ${ALPINE_MIRROR}/${ALPINE_BRANCH}/main/${host_arch}..."
  curl -fsSL "${ALPINE_MIRROR}/${ALPINE_BRANCH}/main/${host_arch}/APKINDEX.tar.gz" -o "$index_tmp"

  pkg_ver="$(tar -xzOf "$index_tmp" APKINDEX | awk '
    $0 == "P:apk-tools-static" { found=1; next }
    found && /^V:/ { print substr($0, 3); exit }
    /^$/ { found=0 }
  ')"
  [[ -n "$pkg_ver" ]] || die "Could not locate apk-tools-static in APKINDEX"

  pkg_file="apk-tools-static-${pkg_ver}.apk"
  log "Downloading ${pkg_file}..."
  curl -fsSL "${ALPINE_MIRROR}/${ALPINE_BRANCH}/main/${host_arch}/${pkg_file}" -o "$pkg_tmp"
  tar -xzOf "$pkg_tmp" sbin/apk.static > "$apk_bin"
  chmod +x "$apk_bin"
  rm -f "$index_tmp" "$pkg_tmp"

  printf '%s\n' "$apk_bin"
}

setup_chroot_mounts() {
  local rootfs="$1"
  mkdir -p "${rootfs}/proc" "${rootfs}/sys" "${rootfs}/dev"
  mount -t proc proc "${rootfs}/proc"
  mount -t sysfs sysfs "${rootfs}/sys"
  mount --bind /dev "${rootfs}/dev"
  CHROOT_MOUNTED="true"
}

teardown_chroot_mounts() {
  local rootfs="$1"
  if [[ "${CHROOT_MOUNTED:-false}" == "true" ]]; then
    umount -lf "${rootfs}/dev" 2>/dev/null || true
    umount -lf "${rootfs}/sys" 2>/dev/null || true
    umount -lf "${rootfs}/proc" 2>/dev/null || true
    CHROOT_MOUNTED="false"
  fi
}

copy_overlay_dir() {
  local src="$1" dst="$2"
  [[ -d "$src" ]] || return 0
  cp -a "${src}/." "${dst}/"
}

configure_rootfs() {
  local rootfs="$1"

  log "Configuring /etc/apk/repositories, fstab, hostname, networking, and overlays..."
  mkdir -p "${rootfs}/etc/apk" "${rootfs}/etc/network" "${rootfs}/etc/mkinitfs"
  generate_apk_repositories > "${rootfs}/etc/apk/repositories"
  generate_fstab > "${rootfs}/etc/fstab"
  generate_interfaces > "${rootfs}/etc/network/interfaces"
  printf '%s\n' "$HOSTNAME" > "${rootfs}/etc/hostname"

  cat > "${rootfs}/etc/hosts" <<EOF
127.0.0.1  localhost ${HOSTNAME}
::1        localhost ${HOSTNAME}
EOF

  copy_overlay_dir "${REPO_ROOT}/overlays/common" "$rootfs"
  if [[ "$PROFILE" == "tui" || "$PROFILE" == "desktop" ]]; then
    copy_overlay_dir "${REPO_ROOT}/overlays/tui" "$rootfs"
    chmod +x "${rootfs}/usr/local/bin/raspos-apps"
    mkdir -p "${rootfs}/usr/share/raspos/addons"
    cp -a "${REPO_ROOT}/addons/." "${rootfs}/usr/share/raspos/addons/"
  fi
  if [[ "$PROFILE" == "desktop" ]]; then
    copy_overlay_dir "${REPO_ROOT}/overlays/desktop" "$rootfs"
  fi

  if [[ "$AUTO_RESIZE" == "true" ]]; then
    chmod +x "${rootfs}/etc/local.d/10-raspos-resize.start"
  else
    rm -f "${rootfs}/etc/local.d/10-raspos-resize.start"
  fi

  if [[ -n "$WIFI_SSID" ]]; then
    mkdir -p "${rootfs}/etc/wpa_supplicant"
    cat > "${rootfs}/etc/wpa_supplicant/wpa_supplicant.conf" <<EOF
ctrl_interface=DIR=/var/run/wpa_supplicant GROUP=netdev
update_config=1
country=US

network={
    ssid="${WIFI_SSID}"
    psk="${WIFI_PSK}"
}
EOF
    chmod 600 "${rootfs}/etc/wpa_supplicant/wpa_supplicant.conf"
  fi

  if [[ "$PROFILE" != "min" ]]; then
    mkdir -p "${rootfs}/etc/doas.d"
    printf 'permit persist :wheel\n' > "${rootfs}/etc/doas.d/wheel.conf"
  fi

  if [[ "$TMUX_AUTOSTART" == "true" ]]; then
    mkdir -p "${rootfs}/etc/profile.d"
    cat > "${rootfs}/etc/profile.d/90-raspos-tmux.sh" <<'EOF'
# Auto-attach or create 'main' tmux session on interactive SSH/TTY login
case "$-" in
  *i*) ;;
  *) return 0 ;;
esac

if [ -t 0 ] && [ -t 1 ] && [ -z "${TMUX:-}" ] && [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && [ "${TERM:-}" != "dumb" ]; then
  if command -v tmux >/dev/null 2>&1; then
    tmux new-session -A -s main || true
  fi
fi
EOF
  fi

  if [[ "$PROFILE" == "desktop" ]]; then
    mkdir -p "${rootfs}/etc/greetd"
    cat > "${rootfs}/etc/greetd/config.toml" <<EOF
[terminal]
vt = 1

[default_session]
command = "tuigreet --cmd 'dbus-run-session Hyprland' --time --remember"
user = "greetd"
EOF
    if [[ -n "$KEYMAP" && -f "${rootfs}/etc/skel/.config/hypr/hyprland.conf" ]]; then
      sed -i "s/kb_layout = .*/kb_layout = ${KEYMAP}/" "${rootfs}/etc/skel/.config/hypr/hyprland.conf"
    fi
  fi
}

ensure_qemu_in_rootfs() {
  local rootfs="$1"
  local host_arch
  host_arch="$(uname -m)"
  if [[ "$host_arch" != "aarch64" ]]; then
    mkdir -p "${rootfs}/usr/bin"
    cp "$QEMU_STATIC" "${rootfs}/usr/bin/qemu-aarch64-static"
  fi
}

configure_in_chroot() {
  local rootfs="$1"
  ensure_qemu_in_rootfs "$rootfs"

  cp /etc/resolv.conf "${rootfs}/etc/resolv.conf"
  setup_chroot_mounts "$rootfs"

  local kver user_shell="/bin/sh" enabled_addons
  kver="$(ls -1 "${rootfs}/lib/modules" | head -n 1)"
  [[ "$PROFILE" != "min" ]] && user_shell="/bin/bash"
  enabled_addons="$(resolve_addons | tr '\n' ' ')"

  chroot "$rootfs" /bin/sh -e <<EOF
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Timezone
if [ -f "/usr/share/zoneinfo/${TIMEZONE}" ]; then
  cp "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
  echo "${TIMEZONE}" > /etc/timezone
fi

# Users and passwords
echo "root:${PASSWORD}" | chpasswd
if ! id "${USERNAME}" >/dev/null 2>&1; then
  adduser -D -s "${user_shell}" "${USERNAME}"
fi
echo "${USERNAME}:${PASSWORD}" | chpasswd
addgroup "${USERNAME}" wheel 2>/dev/null || true

# Base OpenRC services
for svc in devfs dmesg mdev hwdrivers modules; do
  rc-update add "\$svc" sysinit 2>/dev/null || true
done
for svc in sysctl hostname bootmisc syslog networking; do
  rc-update add "\$svc" boot 2>/dev/null || true
done
rc-update add ntpd default 2>/dev/null || true

if [ "${ENABLE_ZRAM}" = "true" ]; then
  rc-update add zram-init default 2>/dev/null || true
fi
if [ "${AUTO_RESIZE}" = "true" ]; then
  rc-update add local default 2>/dev/null || true
fi

case "${SSH_SERVER}" in
  dropbear) rc-update add dropbear default ;;
  openssh)  rc-update add sshd default ;;
esac

if [ -n "${WIFI_SSID}" ]; then
  rc-update add wpa_supplicant boot 2>/dev/null || true
  rc-update add dhcpcd default 2>/dev/null || true
fi

if [ "${PROFILE}" = "desktop" ]; then
  setup-devd udev 2>/dev/null || true
  for grp in seat video audio input netdev; do
    addgroup "${USERNAME}" "\$grp" 2>/dev/null || true
  done
  rc-update add dbus default
  rc-update add elogind default
  rc-update add polkit default 2>/dev/null || true
  rc-update add greetd default
  mkdir -p /var/cache/tuigreet
  if id greetd >/dev/null 2>&1; then
    chown greetd:greetd /var/cache/tuigreet
  fi
  chmod 0755 /var/cache/tuigreet
  mkdir -p "/home/${USERNAME}/.config"
  cp -a /etc/skel/.config/. "/home/${USERNAME}/.config/"
  chown -R "${USERNAME}:${USERNAME}" "/home/${USERNAME}"
fi

# Enable services and groups for enabled awesome-raspberry-pi addons
for addon in ${enabled_addons}; do
  case "\$addon" in
    docker)
      rc-update add docker default 2>/dev/null || true
      addgroup "${USERNAME}" docker 2>/dev/null || true
      ;;
    vpn)
      rc-update add tailscale default 2>/dev/null || true
      ;;
    iot)
      rc-update add mosquitto default 2>/dev/null || true
      addgroup "${USERNAME}" i2c 2>/dev/null || true
      addgroup "${USERNAME}" gpio 2>/dev/null || true
      ;;
    monitoring)
      rc-update add node-exporter default 2>/dev/null || true
      ;;
    audio)
      rc-update add mpd default 2>/dev/null || true
      rc-update add shairport-sync default 2>/dev/null || true
      ;;
  esac
done

# Rebuild initramfs with SD, USB, and Pi 5 NVMe modules
if [ -n "${kver}" ] && command -v mkinitfs >/dev/null 2>&1; then
  mkinitfs -o /boot/initramfs-rpi "${kver}"
fi
EOF

  teardown_chroot_mounts "$rootfs"
  rm -f "${rootfs}/usr/bin/qemu-aarch64-static" "${rootfs}/var/cache/apk/"* "${rootfs}/etc/resolv.conf"
  printf 'nameserver 1.1.1.1\n' > "${rootfs}/etc/resolv.conf"
}

build_rootfs() {
  local rootfs="$1"
  local apk_bin
  local -a pkgs=()

  mapfile -t pkgs < <(resolve_profile_packages)
  apk_bin="$(fetch_apk_static)"

  log "Bootstrapping Alpine ${ALPINE_BRANCH} (aarch64) signing keys..."
  mkdir -p "${rootfs}/etc/apk"
  generate_apk_repositories > "${rootfs}/etc/apk/repositories"

  "$apk_bin" \
    --arch aarch64 \
    --root "$rootfs" \
    --initdb \
    --allow-untrusted \
    --repositories-file "${rootfs}/etc/apk/repositories" \
    --update-cache \
    add alpine-keys

  ensure_qemu_in_rootfs "$rootfs"

  log "Installing ${#pkgs[@]} verified packages into rootfs..."
  "$apk_bin" \
    --arch aarch64 \
    --root "$rootfs" \
    --keys-dir "${rootfs}/etc/apk/keys" \
    --repositories-file "${rootfs}/etc/apk/repositories" \
    add "${pkgs[@]}"

  configure_rootfs "$rootfs"
  configure_in_chroot "$rootfs"
}
