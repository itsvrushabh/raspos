#!/usr/bin/env bash
# Configuration defaults, CLI parsing, and interactive runtime prompts for RaspOS.

set_default_config() {
  # Option 1 defaults: Alpine Linux edge (musl + OpenRC + apk)
  PROFILE="min"
  ALPINE_BRANCH="edge"
  ALPINE_MIRROR="https://dl-cdn.alpinelinux.org/alpine"
  ENABLE_TESTING="false"

  HOSTNAME="raspos"
  USERNAME="pi"
  PASSWORD="raspos"
  TIMEZONE="UTC"
  KEYMAP="us"

  SSH_SERVER="dropbear"
  WIFI_SSID=""
  WIFI_PSK=""

  ENABLE_ZRAM="true"
  AUTO_RESIZE="true"
  BOOT_SIZE_MB="128"
  ROOT_EXTRA_MB="128"
  COMPRESS="none"

  OUTPUT_DIR="${REPO_ROOT}/out"
  CACHE_DIR="${REPO_ROOT}/.cache"
  ADDONS=""
  EXTRA_PACKAGES=""
  TMUX_AUTOSTART="false"

  NON_INTERACTIVE="false"
  DRY_RUN="false"

  DISK_ID="${DISK_ID:-a1b2c3d4}"
  ROOT_UUID="${ROOT_UUID:-}"
}

print_usage() {
  cat <<'EOF'
Usage: ./build.sh [OPTIONS]

Build a unified Raspberry Pi 3/4/5 (aarch64) Alpine Linux edge image.
Without --non-interactive, shows available options and prompts interactively
with Option 1 defaults (press Enter to keep any default).

Options:
  -p, --profile <min|tui|desktop>   Image profile (default: min)
      --addons <csv|all|none>       Awesome-RPi software addons (default: none)
      --extra-packages <pkgs>       Extra Alpine packages (space/comma-separated)
      --tmux-autostart <true|false> Auto-open/attach tmux on SSH/TTY login (default: false)
      --branch <branch>             Alpine branch (default: edge)
      --mirror <url>                Alpine mirror URL (default: https://dl-cdn.alpinelinux.org/alpine)
      --testing <true|false>        Enable Alpine edge/testing repo (default: false)
      --hostname <name>             System hostname (default: raspos)
      --username <name>             Non-root sudo/doas user (default: pi)
      --password <pass>             Password for user and root (default: raspos)
      --timezone <tz>               System timezone (default: UTC)
      --keymap <layout>             Console/desktop keymap (default: us)
      --ssh <dropbear|openssh|none> SSH daemon (default: dropbear)
      --wifi-ssid <ssid>            Optional Wi-Fi SSID
      --wifi-psk <psk>              Optional Wi-Fi passphrase
      --zram <true|false>           Enable zram compressed swap (default: true)
      --auto-resize <true|false>    Expand rootfs on first boot (default: true)
      --boot-size <MB>              FAT32 /boot size in MiB (default: 128)
      --root-extra-mb <MB>          Extra ext4 headroom in MiB (default: 128)
      --compress <none|zstd|xz>     Compress output image (default: none)
  -o, --output-dir <dir>            Output directory (default: ./out)
  -y, --non-interactive             Skip interactive prompts and use CLI flags + defaults
      --dry-run                     Validate config and print build plan without building
  -h, --help                        Show this help message
EOF
}

parse_bool() {
  local val="${1,,}"
  case "$val" in
    true|yes|y|1) echo "true" ;;
    false|no|n|0) echo "false" ;;
    *) die "Invalid boolean value: '$1' (expected true/false)" ;;
  esac
}

validate_positive_int() {
  local name="$1" val="$2"
  [[ "$val" =~ ^[1-9][0-9]*$ ]] || die "$name must be a positive integer (got '$val')"
}

require_arg() {
  [[ $# -ge 2 && -n "${2:-}" ]] || die "Option $1 requires a value"
}

validate_config() {
  PROFILE="${PROFILE,,}"
  case "$PROFILE" in
    min|tui|desktop) ;;
    *) die "Invalid profile '$PROFILE' (expected min, tui, or desktop)" ;;
  esac

  SSH_SERVER="${SSH_SERVER,,}"
  case "$SSH_SERVER" in
    dropbear|openssh|none) ;;
    *) die "Invalid SSH server '$SSH_SERVER' (expected dropbear, openssh, or none)" ;;
  esac

  COMPRESS="${COMPRESS,,}"
  case "$COMPRESS" in
    none|zstd|xz) ;;
    *) die "Invalid compression '$COMPRESS' (expected none, zstd, or xz)" ;;
  esac

  ENABLE_TESTING="$(parse_bool "$ENABLE_TESTING")"
  ENABLE_ZRAM="$(parse_bool "$ENABLE_ZRAM")"
  AUTO_RESIZE="$(parse_bool "$AUTO_RESIZE")"
  TMUX_AUTOSTART="$(parse_bool "$TMUX_AUTOSTART")"

  validate_positive_int "boot-size" "$BOOT_SIZE_MB"
  validate_positive_int "root-extra-mb" "$ROOT_EXTRA_MB"

  resolve_addons >/dev/null

  [[ "$HOSTNAME" =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*$ ]] || die "Invalid hostname: '$HOSTNAME'"
  [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]] || die "Invalid username: '$USERNAME'"
  [[ -n "$PASSWORD" ]] || die "Password cannot be empty"
}

parse_cli_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -p|--profile)       require_arg "$@"; PROFILE="$2"; shift 2 ;;
      --addons)           require_arg "$@"; ADDONS="$2"; shift 2 ;;
      --extra-packages)   require_arg "$@"; EXTRA_PACKAGES="$2"; shift 2 ;;
      --tmux-autostart)   require_arg "$@"; TMUX_AUTOSTART="$2"; shift 2 ;;
      --branch)           require_arg "$@"; ALPINE_BRANCH="$2"; shift 2 ;;
      --mirror)           require_arg "$@"; ALPINE_MIRROR="$2"; shift 2 ;;
      --testing)          require_arg "$@"; ENABLE_TESTING="$2"; shift 2 ;;
      --hostname)         require_arg "$@"; HOSTNAME="$2"; shift 2 ;;
      --username)         require_arg "$@"; USERNAME="$2"; shift 2 ;;
      --password)         require_arg "$@"; PASSWORD="$2"; shift 2 ;;
      --timezone)         require_arg "$@"; TIMEZONE="$2"; shift 2 ;;
      --keymap)           require_arg "$@"; KEYMAP="$2"; shift 2 ;;
      --ssh)              require_arg "$@"; SSH_SERVER="$2"; shift 2 ;;
      --wifi-ssid)        require_arg "$@"; WIFI_SSID="$2"; shift 2 ;;
      --wifi-psk)         require_arg "$@"; WIFI_PSK="$2"; shift 2 ;;
      --zram)             require_arg "$@"; ENABLE_ZRAM="$2"; shift 2 ;;
      --auto-resize)      require_arg "$@"; AUTO_RESIZE="$2"; shift 2 ;;
      --boot-size)        require_arg "$@"; BOOT_SIZE_MB="$2"; shift 2 ;;
      --root-extra-mb)    require_arg "$@"; ROOT_EXTRA_MB="$2"; shift 2 ;;
      --compress)         require_arg "$@"; COMPRESS="$2"; shift 2 ;;
      -o|--output-dir)    require_arg "$@"; OUTPUT_DIR="$2"; shift 2 ;;
      -y|--non-interactive) NON_INTERACTIVE="true"; shift ;;
      --dry-run)          DRY_RUN="true"; shift ;;
      -h|--help)          print_usage; exit 0 ;;
      *)                  die "Unknown option: $1 (use --help)" ;;
    esac
  done
}

prompt_text() {
  local label="$1" default="$2" reply=""
  read -r -p "${label} [${default}]: " reply || true
  if [[ -n "$reply" ]]; then
    printf '%s\n' "$reply"
  else
    printf '%s\n' "$default"
  fi
}

prompt_secret() {
  local label="$1" default="$2" hint="$3" reply=""
  read -r -s -p "${label} [${hint}]: " reply || true
  printf '\n' >&2
  if [[ -n "$reply" ]]; then
    printf '%s\n' "$reply"
  else
    printf '%s\n' "$default"
  fi
}

prompt_choice() {
  local label="$1" default="$2" valid_csv="$3" reply=""
  while true; do
    read -r -p "${label} (${valid_csv}) [${default}]: " reply || true
    reply="${reply:-$default}"
    reply="${reply,,}"
    if [[ ",${valid_csv}," == *",${reply},"* ]]; then
      printf '%s\n' "$reply"
      return 0
    fi
    printf 'Invalid choice "%s". Expected one of: %s\n' "$reply" "$valid_csv" >&2
  done
}

prompt_yes_no() {
  local label="$1" default="$2" hint="Y/n" reply=""
  [[ "$default" == "false" ]] && hint="y/N"
  while true; do
    read -r -p "${label} [${hint}]: " reply || true
    if [[ -z "$reply" ]]; then
      printf '%s\n' "$default"
      return 0
    fi
    case "${reply,,}" in
      y|yes|true|1) printf 'true\n'; return 0 ;;
      n|no|false|0) printf 'false\n'; return 0 ;;
      *) printf 'Please enter y or n.\n' >&2 ;;
    esac
  done
}

print_available_addons() {
  local f name desc
  printf '\nAvailable awesome-raspberry-pi addons (enter comma-separated, "all", or "none"):\n'
  for f in "${REPO_ROOT}/addons"/*.packages; do
    [[ -f "$f" ]] || continue
    name="$(basename "$f" .packages)"
    desc="$(head -n 1 "$f" | sed 's/^# *//')"
    printf '  %-11s %s\n' "$name" "$desc"
  done
}

prompt_runtime_requirements() {
  cat <<'EOF'
=== RaspOS Image Builder (Option 1 Defaults: Alpine Linux edge / musl / OpenRC / apk) ===
Press Enter at any prompt to keep the default value shown in brackets.

Available Profiles:
  min      Bare core OS (minimal idle RAM and storage, nothing extra)
  tui      100% CLI + essential terminal/dev tools + raspos-apps
  desktop  Omarchy-inspired Hyprland Wayland UI + foot + waybar + fuzzel

EOF

  PROFILE="$(prompt_choice "Image profile" "$PROFILE" "min,tui,desktop")"

  print_available_addons
  while true; do
    local addon_default="${ADDONS:-none}"
    local candidate
    candidate="$(prompt_text "Addons" "$addon_default")"
    [[ "${candidate,,}" == "none" ]] && candidate=""
    ADDONS="$candidate"
    if ( resolve_addons >/dev/null ); then
      break
    fi
  done

  EXTRA_PACKAGES="$(prompt_text "Extra Alpine packages (space/comma-separated, or none)" "${EXTRA_PACKAGES:-none}")"
  [[ "${EXTRA_PACKAGES,,}" == "none" ]] && EXTRA_PACKAGES=""
  TMUX_AUTOSTART="$(prompt_yes_no "Auto-open/attach tmux on SSH and TTY login" "$TMUX_AUTOSTART")"

  ALPINE_BRANCH="$(prompt_text "Alpine branch" "$ALPINE_BRANCH")"
  ALPINE_MIRROR="$(prompt_text "Alpine mirror URL" "$ALPINE_MIRROR")"
  ENABLE_TESTING="$(prompt_yes_no "Enable edge/testing repository" "$ENABLE_TESTING")"

  HOSTNAME="$(prompt_text "Hostname" "$HOSTNAME")"
  USERNAME="$(prompt_text "Admin username" "$USERNAME")"
  PASSWORD="$(prompt_secret "User/root password" "$PASSWORD" "default: raspos")"
  TIMEZONE="$(prompt_text "Timezone (e.g. UTC, Asia/Kolkata)" "$TIMEZONE")"
  KEYMAP="$(prompt_text "Keymap" "$KEYMAP")"

  SSH_SERVER="$(prompt_choice "SSH server" "$SSH_SERVER" "dropbear,openssh,none")"
  WIFI_SSID="$(prompt_text "Wi-Fi SSID (leave blank to skip)" "$WIFI_SSID")"
  if [[ -n "$WIFI_SSID" ]]; then
    WIFI_PSK="$(prompt_secret "Wi-Fi passphrase" "$WIFI_PSK" "keep current")"
  fi

  ENABLE_ZRAM="$(prompt_yes_no "Enable zram compressed swap" "$ENABLE_ZRAM")"
  AUTO_RESIZE="$(prompt_yes_no "Auto-expand rootfs on first boot" "$AUTO_RESIZE")"
  BOOT_SIZE_MB="$(prompt_text "Boot partition size (MiB)" "$BOOT_SIZE_MB")"
  ROOT_EXTRA_MB="$(prompt_text "Extra root partition headroom (MiB)" "$ROOT_EXTRA_MB")"
  COMPRESS="$(prompt_choice "Output compression" "$COMPRESS" "none,zstd,xz")"
  OUTPUT_DIR="$(prompt_text "Output directory" "$OUTPUT_DIR")"
}

resolve_addons() {
  local raw="${ADDONS,,}" item f
  local -a list=()

  [[ -z "$raw" || "$raw" == "none" ]] && return 0

  for item in ${raw//,/ }; do
    [[ -n "$item" ]] || continue
    if [[ "$item" == "all" ]]; then
      for f in "${REPO_ROOT}/addons"/*.packages; do
        [[ -f "$f" ]] && list+=("$(basename "$f" .packages)")
      done
    else
      [[ -f "${REPO_ROOT}/addons/${item}.packages" ]] || die "Unknown addon '$item' (see addons/*.packages)"
      list+=("$item")
    fi
  done

  awk '!seen[$0]++' <(printf '%s\n' "${list[@]}")
}

resolve_profile_packages() {
  local -a files=("${REPO_ROOT}/profiles/min.packages")
  local -a pkgs=()
  local file line extra addon

  if [[ "$PROFILE" == "tui" || "$PROFILE" == "desktop" ]]; then
    files+=("${REPO_ROOT}/profiles/tui.packages")
  fi
  if [[ "$PROFILE" == "desktop" ]]; then
    files+=("${REPO_ROOT}/profiles/desktop.packages")
  fi

  while IFS= read -r addon; do
    [[ -n "$addon" ]] && files+=("${REPO_ROOT}/addons/${addon}.packages")
  done < <(resolve_addons)

  for file in "${files[@]}"; do
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%%#*}"
      line="${line// /}"
      [[ -n "$line" ]] && pkgs+=("$line")
    done < "$file"
  done

  case "$SSH_SERVER" in
    dropbear) pkgs+=("dropbear" "dropbear-openrc") ;;
    openssh)  pkgs+=("openssh-server" "openssh-server-common-openrc") ;;
    none)     ;;
  esac

  if [[ -n "$WIFI_SSID" ]]; then
    pkgs+=("wpa_supplicant" "wpa_supplicant-openrc" "dhcpcd" "dhcpcd-openrc")
  fi

  if [[ "$AUTO_RESIZE" == "true" && "$PROFILE" == "min" ]]; then
    pkgs+=("parted" "e2fsprogs-extra")
  fi

  if [[ "$TMUX_AUTOSTART" == "true" ]]; then
    pkgs+=("tmux")
  fi

  if [[ -n "$EXTRA_PACKAGES" ]]; then
    for extra in ${EXTRA_PACKAGES//,/ }; do
      [[ -n "$extra" ]] && pkgs+=("$extra")
    done
  fi

  # Deduplicate while preserving order
  awk '!seen[$0]++' <(printf '%s\n' "${pkgs[@]}")
}

generate_disk_id() {
  if command -v od >/dev/null 2>&1 && [[ -r /dev/urandom ]]; then
    od -An -N4 -tx4 /dev/urandom | tr -d ' \n'
  else
    printf 'a1b2c3d4\n'
  fi
}

generate_root_uuid() {
  if [[ -r /proc/sys/kernel/random/uuid ]]; then
    cat /proc/sys/kernel/random/uuid
  else
    printf '11111111-2222-4333-8444-555555555555\n'
  fi
}

format_vfat_uuid() {
  local hex="${1^^}"
  printf '%s-%s\n' "${hex:0:4}" "${hex:4:4}"
}

print_config_summary() {
  cat <<EOF
--- RaspOS Build Configuration ---
Profile         : ${PROFILE^^}
Base            : Alpine Linux ${ALPINE_BRANCH} (aarch64, musl, OpenRC, apk)
Mirror          : ${ALPINE_MIRROR} (testing=${ENABLE_TESTING})
Targets         : Raspberry Pi 3 / 4 / 5 (unified UUID=${ROOT_UUID})
Hostname / User : ${HOSTNAME} / ${USERNAME}
Timezone/Keymap : ${TIMEZONE} / ${KEYMAP}
SSH             : ${SSH_SERVER}
Wi-Fi           : ${WIFI_SSID:-disabled}
ZRAM / Resize   : zram=${ENABLE_ZRAM}, auto-resize=${AUTO_RESIZE}
Sizes           : boot=${BOOT_SIZE_MB}MiB, root-extra=${ROOT_EXTRA_MB}MiB
Compression     : ${COMPRESS}
Addons          : ${ADDONS:-none}
Extra packages  : ${EXTRA_PACKAGES:-none}
Tmux autostart  : ${TMUX_AUTOSTART}
Output dir      : ${OUTPUT_DIR}
----------------------------------
EOF
}
