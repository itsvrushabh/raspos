#!/usr/bin/env bash
set -Eeuo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/config.sh
source "${REPO_ROOT}/lib/config.sh"
# shellcheck source=lib/rootfs.sh
source "${REPO_ROOT}/lib/rootfs.sh"
# shellcheck source=lib/image.sh
source "${REPO_ROOT}/lib/image.sh"

WORK_DIR=""
LOOP_DEV=""
ROOT_MOUNTED="false"
BOOT_MOUNTED="false"
CHROOT_MOUNTED="false"
QEMU_STATIC=""

log() {
  printf '[raspos] %s\n' "$*" >&2
}

die() {
  printf '[raspos] ERROR: %s\n' "$*" >&2
  exit 1
}

cleanup() {
  set +e
  if [[ -n "$WORK_DIR" && -d "${WORK_DIR}/rootfs" ]]; then
    teardown_chroot_mounts "${WORK_DIR}/rootfs"
  fi
  if [[ "$BOOT_MOUNTED" == "true" && -n "$WORK_DIR" ]]; then
    umount -lf "${WORK_DIR}/mnt/boot" 2>/dev/null || true
  fi
  if [[ "$ROOT_MOUNTED" == "true" && -n "$WORK_DIR" ]]; then
    umount -lf "${WORK_DIR}/mnt" 2>/dev/null || true
  fi
  if [[ -n "$LOOP_DEV" ]]; then
    losetup -d "$LOOP_DEV" 2>/dev/null || true
  fi
  if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then
    rm -rf "$WORK_DIR"
  fi
}

check_host_requirements() {
  [[ "${EUID}" -eq 0 ]] || die "Build requires root privileges (run with sudo ./build.sh)"

  local cmd
  for cmd in curl tar gzip sha256sum sfdisk losetup mkfs.vfat mkfs.ext4 truncate du awk; do
    command -v "$cmd" >/dev/null 2>&1 || die "Missing required host tool: $cmd"
  done

  if [[ "$COMPRESS" == "zstd" ]]; then
    command -v zstd >/dev/null 2>&1 || die "Compression 'zstd' selected, but zstd is not installed"
  elif [[ "$COMPRESS" == "xz" ]]; then
    command -v xz >/dev/null 2>&1 || die "Compression 'xz' selected, but xz is not installed"
  fi

  local host_arch
  host_arch="$(uname -m)"
  if [[ "$host_arch" != "aarch64" ]]; then
    if command -v qemu-aarch64-static >/dev/null 2>&1; then
      QEMU_STATIC="$(command -v qemu-aarch64-static)"
    elif command -v qemu-aarch64 >/dev/null 2>&1; then
      QEMU_STATIC="$(command -v qemu-aarch64)"
    else
      die "Missing qemu-aarch64-static for cross-building aarch64 on ${host_arch}"
    fi
    if [[ ! -d /proc/sys/fs/binfmt_misc ]] || ! grep -rq 'aarch64' /proc/sys/fs/binfmt_misc/ 2>/dev/null; then
      die "binfmt_misc for qemu-aarch64 is not active on this host (enable qemu-user-static-binfmt or binfmt-support)"
    fi
  fi
}

run_dry_run() {
  local preview_dir="${OUTPUT_DIR}/dry-run-${PROFILE}"
  local -a pkgs=()
  mapfile -t pkgs < <(resolve_profile_packages)

  mkdir -p "$preview_dir"
  generate_apk_repositories > "${preview_dir}/repositories"
  generate_fstab > "${preview_dir}/fstab"
  generate_config_txt > "${preview_dir}/config.txt"
  generate_cmdline_txt > "${preview_dir}/cmdline.txt"
  printf '%s\n' "${pkgs[@]}" > "${preview_dir}/packages.txt"

  print_config_summary
  printf 'Packages (%d): %s\n' "${#pkgs[@]}" "${pkgs[*]}"
  printf 'Dry-run preview files written to: %s\n' "$preview_dir"
}

main() {
  trap cleanup EXIT

  set_default_config
  DISK_ID="$(generate_disk_id)"
  parse_cli_args "$@"

  if [[ "$NON_INTERACTIVE" != "true" ]]; then
    prompt_runtime_requirements
  fi

  validate_config

  if [[ "$DRY_RUN" == "true" ]]; then
    run_dry_run
    return 0
  fi

  print_config_summary
  check_host_requirements

  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/raspos-build.XXXXXX")"
  mkdir -p "${WORK_DIR}/rootfs" "${WORK_DIR}/mnt"

  build_rootfs "${WORK_DIR}/rootfs"
  assemble_disk_image "${WORK_DIR}/rootfs" "${WORK_DIR}/mnt"
}

main "$@"
