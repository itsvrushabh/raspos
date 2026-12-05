#!/usr/bin/env bash
set -Eeuo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_OUT="$(mktemp -d "${TMPDIR:-/tmp}/raspos-test.XXXXXX")"
trap 'rm -rf "$TMP_OUT"' EXIT

assert_contains() {
  local file="$1" pattern="$2"
  grep -Fq "$pattern" "$file" || {
    printf 'FAIL: expected "%s" in %s\n' "$pattern" "$file" >&2
    exit 1
  }
}

assert_not_contains() {
  local file="$1" pattern="$2"
  if grep -Fq "$pattern" "$file"; then
    printf 'FAIL: did not expect "%s" in %s\n' "$pattern" "$file" >&2
    exit 1
  fi
}

echo "[test] 1. Shell syntax check"
bash -n "${REPO_ROOT}/build.sh" "${REPO_ROOT}/lib/config.sh" "${REPO_ROOT}/lib/rootfs.sh" "${REPO_ROOT}/lib/image.sh"
sh -n "${REPO_ROOT}/overlays/tui/usr/local/bin/raspos-apps" "${REPO_ROOT}/overlays/common/etc/local.d/10-raspos-resize.start"

echo "[test] 2. --help check"
"${REPO_ROOT}/build.sh" --help | grep -Fq "Usage: ./build.sh"

echo "[test] 3. Dry-run MIN (Option 1 defaults)"
"${REPO_ROOT}/build.sh" -y --dry-run -o "$TMP_OUT" >/dev/null
assert_contains "${TMP_OUT}/dry-run-min/repositories" "alpine/edge/main"
assert_contains "${TMP_OUT}/dry-run-min/repositories" "alpine/edge/community"
assert_not_contains "${TMP_OUT}/dry-run-min/repositories" "alpine/edge/testing"
assert_contains "${TMP_OUT}/dry-run-min/config.txt" "arm_64bit=1"
assert_contains "${TMP_OUT}/dry-run-min/config.txt" "include usercfg.txt"
assert_contains "${TMP_OUT}/dry-run-min/usercfg.txt" "gpu_mem=32"
assert_contains "${TMP_OUT}/dry-run-min/cmdline.txt" "root=UUID="
assert_not_contains "${TMP_OUT}/dry-run-min/cmdline.txt" "PARTUUID="
assert_contains "${TMP_OUT}/dry-run-min/fstab" "UUID="
assert_not_contains "${TMP_OUT}/dry-run-min/fstab" "PARTUUID="
assert_contains "${TMP_OUT}/dry-run-min/cmdline.txt" "nvme"
assert_contains "${TMP_OUT}/dry-run-min/packages.txt" "linux-rpi"
assert_contains "${TMP_OUT}/dry-run-min/packages.txt" "dropbear"
assert_not_contains "${TMP_OUT}/dry-run-min/packages.txt" "hyprland"

echo "[test] 4. Dry-run TUI + Wi-Fi + testing + openssh"
"${REPO_ROOT}/build.sh" -y --dry-run \
  --profile tui \
  --testing true \
  --ssh openssh \
  --wifi-ssid TestNet \
  --wifi-psk SecretPass \
  -o "$TMP_OUT" >/dev/null
assert_contains "${TMP_OUT}/dry-run-tui/repositories" "alpine/edge/testing"
assert_contains "${TMP_OUT}/dry-run-tui/packages.txt" "neovim"
assert_contains "${TMP_OUT}/dry-run-tui/packages.txt" "openssh-server"
assert_contains "${TMP_OUT}/dry-run-tui/packages.txt" "openssh-server-common-openrc"
assert_not_contains "${TMP_OUT}/dry-run-tui/packages.txt" "openssh-server-openrc"
assert_contains "${TMP_OUT}/dry-run-tui/packages.txt" "wpa_supplicant"
assert_not_contains "${TMP_OUT}/dry-run-tui/packages.txt" "hyprland"

echo "[test] 5. Dry-run DESKTOP + extra packages"
"${REPO_ROOT}/build.sh" -y --dry-run --profile desktop --extra-packages "vim,htop" -o "$TMP_OUT" >/dev/null
assert_contains "${TMP_OUT}/dry-run-desktop/usercfg.txt" "dtoverlay=vc4-kms-v3d"
assert_contains "${TMP_OUT}/dry-run-desktop/packages.txt" "hyprland"
assert_contains "${TMP_OUT}/dry-run-desktop/packages.txt" "vim"
assert_contains "${TMP_OUT}/dry-run-desktop/packages.txt" "htop"

echo "[test] 6. Interactive wizard: shows options and accepts Option 1 defaults via Enter"
printf '\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n' | "${REPO_ROOT}/build.sh" --dry-run -o "${TMP_OUT}/interactive-default" > "${TMP_OUT}/wizard.out" 2>&1
assert_contains "${TMP_OUT}/wizard.out" "Available Profiles:"
assert_contains "${TMP_OUT}/wizard.out" "Available awesome-raspberry-pi addons"
assert_contains "${TMP_OUT}/interactive-default/dry-run-min/repositories" "alpine/edge/main"
assert_contains "${TMP_OUT}/interactive-default/dry-run-min/packages.txt" "zram-init"

echo "[test] 7. Interactive wizard: custom profile + addons selection"
printf 'tui\ndocker,iot\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n\n' | "${REPO_ROOT}/build.sh" --dry-run -o "${TMP_OUT}/interactive-custom" >/dev/null 2>&1
assert_contains "${TMP_OUT}/interactive-custom/dry-run-tui/packages.txt" "neovim"
assert_contains "${TMP_OUT}/interactive-custom/dry-run-tui/packages.txt" "docker"
assert_contains "${TMP_OUT}/interactive-custom/dry-run-tui/packages.txt" "mosquitto"

echo "[test] 8. Addons resolution (mixed-case, all, raspos-apps list/info, and unknown addon rejection)"
"${REPO_ROOT}/build.sh" -y --dry-run --addons Docker,VPN -o "${TMP_OUT}/addons" >/dev/null
assert_contains "${TMP_OUT}/addons/dry-run-min/packages.txt" "docker"
assert_contains "${TMP_OUT}/addons/dry-run-min/packages.txt" "wireguard-tools"
assert_contains "${TMP_OUT}/addons/dry-run-min/packages.txt" "tailscale"
assert_not_contains "${TMP_OUT}/addons/dry-run-min/packages.txt" "samba"

RASPOS_ADDONS_DIR="${REPO_ROOT}/addons" "${REPO_ROOT}/overlays/tui/usr/local/bin/raspos-apps" list > "${TMP_OUT}/apps-list.txt"
assert_contains "${TMP_OUT}/apps-list.txt" "docker"
RASPOS_ADDONS_DIR="${REPO_ROOT}/addons" "${REPO_ROOT}/overlays/tui/usr/local/bin/raspos-apps" info docker > "${TMP_OUT}/apps-info.txt"
assert_contains "${TMP_OUT}/apps-info.txt" "docker-cli-compose"

"${REPO_ROOT}/build.sh" -y --dry-run --addons all -o "${TMP_OUT}/addons-all" >/dev/null
assert_contains "${TMP_OUT}/addons-all/dry-run-min/packages.txt" "samba"
assert_contains "${TMP_OUT}/addons-all/dry-run-min/packages.txt" "kodi"

if "${REPO_ROOT}/build.sh" -y --dry-run --addons unknown_addon -o "$TMP_OUT" 2>/dev/null; then
  echo "FAIL: expected unknown addon to fail" >&2
  exit 1
fi
if "${REPO_ROOT}/build.sh" -y --dry-run --profile badprofile -o "$TMP_OUT" 2>/dev/null; then
  echo "FAIL: expected invalid profile to fail" >&2
  exit 1
fi

echo "[test] 9. Tmux autostart on MIN + nas-delta config"
"${REPO_ROOT}/build.sh" -y --dry-run \
  --profile min \
  --addons docker \
  --tmux-autostart true \
  --ssh openssh \
  --hostname nas-delta \
  --username piuser \
  --timezone Asia/Kolkata \
  --compress zstd \
  -o "${TMP_OUT}/nas-delta" >/dev/null
assert_contains "${TMP_OUT}/nas-delta/dry-run-min/packages.txt" "tmux"
assert_contains "${TMP_OUT}/nas-delta/dry-run-min/packages.txt" "docker"
assert_contains "${TMP_OUT}/nas-delta/dry-run-min/packages.txt" "openssh-server"
assert_contains "${TMP_OUT}/nas-delta/dry-run-min/packages.txt" "openssh-server-common-openrc"

echo "[test] 10. copy_boot_files handles cyclic /boot/boot -> . symlink"
mkdir -p "${TMP_OUT}/boot-src/overlays" "${TMP_OUT}/boot-dst"
echo "kernel" > "${TMP_OUT}/boot-src/vmlinuz-rpi"
echo "dtbo" > "${TMP_OUT}/boot-src/overlays/vc4.dtbo"
ln -s . "${TMP_OUT}/boot-src/boot"
(
  # shellcheck source=lib/image.sh
  source "${REPO_ROOT}/lib/image.sh"
  copy_boot_files "${TMP_OUT}/boot-src" "${TMP_OUT}/boot-dst"
)
assert_contains "${TMP_OUT}/boot-dst/vmlinuz-rpi" "kernel"
assert_contains "${TMP_OUT}/boot-dst/overlays/vc4.dtbo" "dtbo"

echo "[test] 11. CLI flag values matching other flag names (--password -h)"
"${REPO_ROOT}/build.sh" -y --dry-run --password -h --wifi-ssid Test --wifi-psk -p -o "${TMP_OUT}/edge" >/dev/null
assert_contains "${TMP_OUT}/edge/dry-run-min/packages.txt" "wpa_supplicant"

echo "[test] ALL PASSED"
