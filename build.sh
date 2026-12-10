#!/usr/bin/env bash
#
# Silen Linux 2.0 — Event Horizon build controller.
#
# This script is intentionally a thin, safe dispatcher. Complex build stages
# are owned by their component scripts and are not implemented yet. A stage
# must never report success unless it actually performed its work.

set -euo pipefail

readonly PROJECT_NAME="Silen Linux 2.0 (Event Horizon)"
readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly PROJECT_ROOT="$SCRIPT_DIR"
readonly OUT_DIR="$PROJECT_ROOT/out"
readonly LOG_DIR="$OUT_DIR/logs"
readonly BOOTSTRAP_SCRIPT="$PROJECT_ROOT/bootstrap/bootstrap.sh"
readonly KERNEL_SCRIPT="$PROJECT_ROOT/kernel/silen-kbuild"
readonly ISO_SCRIPT="$PROJECT_ROOT/iso/build-iso.sh"
readonly PACKAGES_REPO="$PROJECT_ROOT/../packages"

LOG_FILE=""

log() {
    local line
    line="[$(date -u +%Y-%m-%dT%H:%M:%SZ)] $*"
    printf '%s\n' "$line"
    if [[ -n "$LOG_FILE" ]]; then
        printf '%s\n' "$line" >>"$LOG_FILE"
    fi
}

die() {
    log "ERROR: $*"
    exit 1
}

usage() {
    cat <<EOF
$PROJECT_NAME build controller

Usage:
  ./build.sh <command> [arguments]

Commands:
  bootstrap   Build the independent base system (implementation pending)
  kernel      Build the Linux kernel (see kernel/silen-kbuild)
  packages    Build SPK binary packages (implementation pending)
  iso         Assemble the bootable ISO (implementation pending)
  all         Run bootstrap, kernel, packages, and iso in order
  clean       Remove generated data under out/ only
  help        Show this help

The commands are placeholders except for clean/help. Stages that are not
implemented exit with an explicit "implementation pending" error.

Generated files stay under:
  out/work/  out/rootfs/  out/packages/  out/iso/  out/logs/
EOF
}

init_output_tree() {
    mkdir -p \
        "$OUT_DIR/work" \
        "$OUT_DIR/rootfs" \
        "$OUT_DIR/packages" \
        "$OUT_DIR/iso" \
        "$LOG_DIR"
}

init_logging() {
    local stamp
    stamp="$(date -u +%Y%m%dT%H%M%SZ)"
    LOG_FILE="$LOG_DIR/build-$stamp-$$.log"
    : >"$LOG_FILE"
}

require_commands() {
    local cmd
    local missing=()
    for cmd in "$@"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$cmd")
        fi
    done
    if ((${#missing[@]} > 0)); then
        die "missing required command(s): ${missing[*]}"
    fi
}

report_optional_tools() {
    local cmd
    local missing=()
    for cmd in "$@"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$cmd")
        fi
    done
    if ((${#missing[@]} > 0)); then
        log "warning: optional tool(s) not found on this host: ${missing[*]}"
        log "hint: use the development container described in docs/development-environment.md"
    else
        log "dependency check: all listed optional tools are available"
    fi
}

run_component() {
    local script="$1"
    shift

    [[ -f "$script" ]] || die "component script missing: $script"
    [[ -x "$script" ]] || die "component script is not executable: $script (run chmod +x)"
    log "dispatching to $script $*"
    "$script" "$@"
}

cmd_bootstrap() {
    log "stage: bootstrap"
    require_commands git tar
    report_optional_tools podman buildah
    run_component "$BOOTSTRAP_SCRIPT" "$@"
}

cmd_kernel() {
    local -a args=("$@")
    log "stage: kernel"
    require_commands git tar
    report_optional_tools make gcc bison flex bc perl cpio zstd curl xz
    if ((${#args[@]} == 0)); then
        args=(latest)
    fi
    run_component "$KERNEL_SCRIPT" "${args[@]}"
}

cmd_packages() {
    log "stage: packages"
    require_commands git tar
    if ! command -v spk >/dev/null 2>&1; then
        die "package build integration is pending: build and install SPK first (see $PACKAGES_REPO and docs/spk-format.md)"
    fi
    if [[ ! -d "$PACKAGES_REPO" ]]; then
        die "package repository not found at $PACKAGES_REPO"
    fi
    report_optional_tools cmake ninja
    die "package build integration is pending: 'spk build' is not implemented yet"
}

cmd_iso() {
    log "stage: iso"
    require_commands git tar
    report_optional_tools xorriso mksquashfs grub-mkrescue mtools
    run_component "$ISO_SCRIPT" "$@"
}

cmd_all() {
    log "stage: all (bootstrap -> kernel -> packages -> iso)"
    cmd_bootstrap
    cmd_kernel
    cmd_packages
    cmd_iso
}

cmd_clean() {
    local real_root real_out target
    real_root="$(realpath -m -- "$PROJECT_ROOT")"
    real_out="$(realpath -m -- "$OUT_DIR")"

    [[ "$real_out" == "$real_root/out" ]] \
        || die "refusing to clean unexpected path: $real_out"

    log "cleaning generated data under $real_out"
    for target in "$OUT_DIR/work" "$OUT_DIR/rootfs" "$OUT_DIR/packages" "$OUT_DIR/iso" "$OUT_DIR/logs"; do
        [[ "$(realpath -m -- "$target")" == "$real_out/"* ]] \
            || die "refusing to remove path outside out/: $target"
        rm -rf -- "$target"
        mkdir -p -- "$target"
    done
    log "clean complete"
}

main() {
    init_output_tree
    init_logging

    local command="${1:-help}"
    if (($# > 0)); then
        shift
    fi

    log "$PROJECT_NAME"
    log "project root: $PROJECT_ROOT"
    log "log file: $LOG_FILE"

    case "$command" in
        bootstrap) cmd_bootstrap "$@" ;;
        kernel)    cmd_kernel "$@" ;;
        packages)  cmd_packages "$@" ;;
        iso)       cmd_iso "$@" ;;
        all)       cmd_all "$@" ;;
        clean)     cmd_clean "$@" ;;
        help|-h|--help) usage ;;
        *)
            usage >&2
            die "unknown command: $command"
            ;;
    esac
}

main "$@"
