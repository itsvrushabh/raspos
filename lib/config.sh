#!/usr/bin/env bash
# Configuration defaults, prompt.md parser, and CLI overrides for RaspOS.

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

  PROMPT_FILE="${REPO_ROOT}/prompt.md"
  EXPLICIT_PROMPT="false"
  DRY_RUN="false"

  DISK_ID="${DISK_ID:-a1b2c3d4}"
}

print_usage() {
  cat <<'EOF'
Usage: ./build.sh [OPTIONS]

Build a unified Raspberry Pi 3/4/5 (aarch64) Alpine Linux edge image.
Reads requirements from ./prompt.md by default; CLI flags override prompt.md.

Options:
      --prompt <file>               Requirements file (default: ./prompt.md)
  -p, --profile <min|tui|desktop>   Image profile (default: min)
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
      --addons <csv|all>            Awesome-RPi software addons (default: none)
      --extra-packages <pkgs>       Extra Alpine packages (space/comma-separated)
  -o, --output-dir <dir>            Output directory (default: ./out)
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

trim_ws() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s\n' "$s"
}

strip_quotes() {
  local s="$1"
  if [[ ( "$s" == \"*\" && "$s" == *\" ) || ( "$s" == \'*\' && "$s" == *\' ) ]]; then
    s="${s:1:${#s}-2}"
  fi
  printf '%s\n' "$s"
}

apply_prompt_setting() {
  local key="$1" val="$2"
  case "$key" in
    profile)        PROFILE="$val" ;;
    branch)         ALPINE_BRANCH="$val" ;;
    mirror)         ALPINE_MIRROR="$val" ;;
    testing)        ENABLE_TESTING="$val" ;;
    hostname)       HOSTNAME="$val" ;;
    username)       USERNAME="$val" ;;
    password)       PASSWORD="$val" ;;
    timezone)       TIMEZONE="$val" ;;
    keymap)         KEYMAP="$val" ;;
    ssh)            SSH_SERVER="$val" ;;
    wifi_ssid)      WIFI_SSID="$val" ;;
    wifi_psk)       WIFI_PSK="$val" ;;
    zram)           ENABLE_ZRAM="$val" ;;
    auto_resize)    AUTO_RESIZE="$val" ;;
    boot_size_mb)   BOOT_SIZE_MB="$val" ;;
    root_extra_mb)  ROOT_EXTRA_MB="$val" ;;
    compress)       COMPRESS="$val" ;;
    addons)         ADDONS="$val" ;;
    extra_packages) EXTRA_PACKAGES="$val" ;;
    output_dir)
      if [[ "$val" == /* ]]; then
        OUTPUT_DIR="$val"
      else
        OUTPUT_DIR="${REPO_ROOT}/${val}"
      fi
      ;;
    *) return 1 ;;
  esac
}

load_prompt_file() {
  if [[ ! -f "$PROMPT_FILE" ]]; then
    if [[ "$EXPLICIT_PROMPT" == "true" ]]; then
      die "Prompt file not found: $PROMPT_FILE"
    fi
    return 0
  fi

  local has_config_heading="false" in_section="true" line key val
  if grep -Eq '^[[:space:]]*##[[:space:]]+Configuration[[:space:]]*$' "$PROMPT_FILE"; then
    has_config_heading="true"
    in_section="false"
  fi

  while IFS= read -r line || [[ -n "$line" ]]; do
    line="$(trim_ws "$line")"
    [[ -z "$line" ]] && continue

    if [[ "$has_config_heading" == "true" ]]; then
      if [[ "$line" =~ ^##[[:space:]]+Configuration$ ]]; then
        in_section="true"
        continue
      elif [[ "$line" == \#\#\ * ]]; then
        in_section="false"
        continue
      fi
      [[ "$in_section" == "true" ]] || continue
    fi

    [[ "$line" == \#* ]] && continue
    line="${line#- }"
    line="$(trim_ws "$line")"

    if [[ "$line" =~ ^\`?([a-z0-9_]+)\`?[[:space:]]*:[[:space:]]*(.*)$ ]]; then
      key="${BASH_REMATCH[1]}"
      val="$(trim_ws "${BASH_REMATCH[2]}")"
      val="$(strip_quotes "$val")"
      apply_prompt_setting "$key" "$val" || true
    fi
  done < "$PROMPT_FILE"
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

  validate_positive_int "boot-size" "$BOOT_SIZE_MB"
  validate_positive_int "root-extra-mb" "$ROOT_EXTRA_MB"

  resolve_addons >/dev/null

  [[ "$HOSTNAME" =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*$ ]] || die "Invalid hostname: '$HOSTNAME'"
  [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]] || die "Invalid username: '$USERNAME'"
  [[ -n "$PASSWORD" ]] || die "Password cannot be empty"
}

require_arg() {
  [[ $# -ge 2 && -n "${2:-}" ]] || die "Option $1 requires a value"
}

preparse_cli_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --prompt)
        require_arg "$@"
        PROMPT_FILE="$2"
        EXPLICIT_PROMPT="true"
        shift 2
        ;;
      -p|--profile|--branch|--mirror|--testing|--hostname|--username|--password|--timezone|--keymap|--ssh|--wifi-ssid|--wifi-psk|--zram|--auto-resize|--boot-size|--root-extra-mb|--compress|--addons|--extra-packages|-o|--output-dir)
        require_arg "$@"
        shift 2
        ;;
      -h|--help)
        print_usage
        exit 0
        ;;
      --dry-run)
        shift
        ;;
      *)
        die "Unknown option: $1 (use --help)"
        ;;
    esac
  done
}

parse_cli_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --prompt)           require_arg "$@"; shift 2 ;;
      -p|--profile)       require_arg "$@"; PROFILE="$2"; shift 2 ;;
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
      --addons)           require_arg "$@"; ADDONS="$2"; shift 2 ;;
      --extra-packages)   require_arg "$@"; EXTRA_PACKAGES="$2"; shift 2 ;;
      -o|--output-dir)    require_arg "$@"; OUTPUT_DIR="$2"; shift 2 ;;
      --dry-run)          DRY_RUN="true"; shift ;;
      -h|--help)          print_usage; exit 0 ;;
      *)                  die "Unknown option: $1 (use --help)" ;;
    esac
  done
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
    openssh)  pkgs+=("openssh-server" "openssh-server-openrc") ;;
    none)     ;;
  esac

  if [[ -n "$WIFI_SSID" ]]; then
    pkgs+=("wpa_supplicant" "wpa_supplicant-openrc" "dhcpcd" "dhcpcd-openrc")
  fi

  if [[ "$AUTO_RESIZE" == "true" && "$PROFILE" == "min" ]]; then
    pkgs+=("parted" "e2fsprogs-extra")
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

print_config_summary() {
  cat <<EOF
--- RaspOS Build Configuration ---
Prompt file     : ${PROMPT_FILE}
Profile         : ${PROFILE^^}
Base            : Alpine Linux ${ALPINE_BRANCH} (aarch64, musl, OpenRC, apk)
Mirror          : ${ALPINE_MIRROR} (testing=${ENABLE_TESTING})
Targets         : Raspberry Pi 3 / 4 / 5 (unified PARTUUID=${DISK_ID})
Hostname / User : ${HOSTNAME} / ${USERNAME}
Timezone/Keymap : ${TIMEZONE} / ${KEYMAP}
SSH             : ${SSH_SERVER}
Wi-Fi           : ${WIFI_SSID:-disabled}
ZRAM / Resize   : zram=${ENABLE_ZRAM}, auto-resize=${AUTO_RESIZE}
Sizes           : boot=${BOOT_SIZE_MB}MiB, root-extra=${ROOT_EXTRA_MB}MiB
Compression     : ${COMPRESS}
Addons          : ${ADDONS:-none}
Extra packages  : ${EXTRA_PACKAGES:-none}
Output dir      : ${OUTPUT_DIR}
----------------------------------
EOF
}
