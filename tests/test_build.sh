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
"${REPO_ROOT}/build.sh" --help | grep -Fq "prompt.md"

echo "[test] 3. Dry-run MIN from default prompt.md (Option 1 defaults)"
"${REPO_ROOT}/build.sh" --dry-run -o "$TMP_OUT" >/dev/null
assert_contains "${TMP_OUT}/dry-run-min/repositories" "alpine/edge/main"
assert_contains "${TMP_OUT}/dry-run-min/repositories" "alpine/edge/community"
assert_not_contains "${TMP_OUT}/dry-run-min/repositories" "alpine/edge/testing"
assert_contains "${TMP_OUT}/dry-run-min/config.txt" "arm_64bit=1"
assert_contains "${TMP_OUT}/dry-run-min/config.txt" "gpu_mem=16"
assert_contains "${TMP_OUT}/dry-run-min/cmdline.txt" "nvme"
assert_contains "${TMP_OUT}/dry-run-min/packages.txt" "linux-rpi"
assert_contains "${TMP_OUT}/dry-run-min/packages.txt" "dropbear"
assert_not_contains "${TMP_OUT}/dry-run-min/packages.txt" "hyprland"

echo "[test] 4. Dry-run TUI + Wi-Fi + testing + openssh via CLI overrides"
"${REPO_ROOT}/build.sh" --dry-run \
  --profile tui \
  --testing true \
  --ssh openssh \
  --wifi-ssid TestNet \
  --wifi-psk SecretPass \
  -o "$TMP_OUT" >/dev/null
assert_contains "${TMP_OUT}/dry-run-tui/repositories" "alpine/edge/testing"
assert_contains "${TMP_OUT}/dry-run-tui/packages.txt" "neovim"
assert_contains "${TMP_OUT}/dry-run-tui/packages.txt" "openssh-server"
assert_contains "${TMP_OUT}/dry-run-tui/packages.txt" "wpa_supplicant"
assert_not_contains "${TMP_OUT}/dry-run-tui/packages.txt" "hyprland"

echo "[test] 5. Custom prompt.md parsing + CLI override precedence"
cat > "${TMP_OUT}/custom-prompt.md" <<'EOF'
# Custom Requirements

## Configuration

- profile: desktop
- testing: true
- ssh: none
- extra_packages: "vim, htop"

## Field Reference

- `profile`: `min` | `tui` | `desktop`
EOF

"${REPO_ROOT}/build.sh" --dry-run --prompt "${TMP_OUT}/custom-prompt.md" -o "${TMP_OUT}/custom" >/dev/null
assert_contains "${TMP_OUT}/custom/dry-run-desktop/config.txt" "dtoverlay=vc4-kms-v3d"
assert_contains "${TMP_OUT}/custom/dry-run-desktop/repositories" "alpine/edge/testing"
assert_contains "${TMP_OUT}/custom/dry-run-desktop/packages.txt" "hyprland"
assert_contains "${TMP_OUT}/custom/dry-run-desktop/packages.txt" "vim"
assert_contains "${TMP_OUT}/custom/dry-run-desktop/packages.txt" "htop"
assert_not_contains "${TMP_OUT}/custom/dry-run-desktop/packages.txt" "dropbear"

"${REPO_ROOT}/build.sh" --dry-run --prompt "${TMP_OUT}/custom-prompt.md" --profile tui -o "${TMP_OUT}/override" >/dev/null
assert_contains "${TMP_OUT}/override/dry-run-tui/packages.txt" "neovim"
assert_not_contains "${TMP_OUT}/override/dry-run-tui/packages.txt" "hyprland"

echo "[test] 6. CLI flag values matching other flag names (--password --prompt)"
"${REPO_ROOT}/build.sh" --dry-run --password --prompt --wifi-ssid Test --wifi-psk -h -o "${TMP_OUT}/edge" >/dev/null
assert_contains "${TMP_OUT}/edge/dry-run-min/packages.txt" "wpa_supplicant"

echo "[test] 7. Addons resolution (mixed-case, all, raspos-apps list/info, and unknown addon rejection)"
"${REPO_ROOT}/build.sh" --dry-run --addons Docker,VPN -o "${TMP_OUT}/addons" >/dev/null
assert_contains "${TMP_OUT}/addons/dry-run-min/packages.txt" "docker"
assert_contains "${TMP_OUT}/addons/dry-run-min/packages.txt" "wireguard-tools"
assert_contains "${TMP_OUT}/addons/dry-run-min/packages.txt" "tailscale"
assert_not_contains "${TMP_OUT}/addons/dry-run-min/packages.txt" "samba"

RASPOS_ADDONS_DIR="${REPO_ROOT}/addons" "${REPO_ROOT}/overlays/tui/usr/local/bin/raspos-apps" list > "${TMP_OUT}/apps-list.txt"
assert_contains "${TMP_OUT}/apps-list.txt" "docker"
RASPOS_ADDONS_DIR="${REPO_ROOT}/addons" "${REPO_ROOT}/overlays/tui/usr/local/bin/raspos-apps" info docker > "${TMP_OUT}/apps-info.txt"
assert_contains "${TMP_OUT}/apps-info.txt" "docker-cli-compose"

"${REPO_ROOT}/build.sh" --dry-run --addons all -o "${TMP_OUT}/addons-all" >/dev/null
assert_contains "${TMP_OUT}/addons-all/dry-run-min/packages.txt" "docker"
assert_contains "${TMP_OUT}/addons-all/dry-run-min/packages.txt" "samba"
assert_contains "${TMP_OUT}/addons-all/dry-run-min/packages.txt" "mosquitto"
assert_contains "${TMP_OUT}/addons-all/dry-run-min/packages.txt" "kodi"
assert_contains "${TMP_OUT}/addons-all/dry-run-min/packages.txt" "prometheus-node-exporter"

if "${REPO_ROOT}/build.sh" --dry-run --addons unknown_addon -o "$TMP_OUT" 2>/dev/null; then
  echo "FAIL: expected unknown addon to fail" >&2
  exit 1
fi

echo "[test] 8. Reject missing explicit --prompt file and invalid profile"
if "${REPO_ROOT}/build.sh" --dry-run --prompt "${TMP_OUT}/does-not-exist.md" -o "$TMP_OUT" 2>/dev/null; then
  echo "FAIL: expected missing --prompt file to fail" >&2
  exit 1
fi
if "${REPO_ROOT}/build.sh" --dry-run --profile badprofile -o "$TMP_OUT" 2>/dev/null; then
  echo "FAIL: expected invalid profile to fail" >&2
  exit 1
fi

echo "[test] ALL PASSED"
