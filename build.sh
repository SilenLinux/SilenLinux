#!/usr/bin/env bash
# Main build controller. Unfinished stages fail with a clear message.

set -euo pipefail

readonly PROJECT_NAME="Silen Linux"
readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly PROJECT_ROOT="$SCRIPT_DIR"
readonly OUT_DIR="$PROJECT_ROOT/out"
readonly LOG_DIR="$OUT_DIR/logs"
readonly BOOTSTRAP_SCRIPT="$PROJECT_ROOT/bootstrap/bootstrap.sh"
readonly KERNEL_SCRIPT="$PROJECT_ROOT/kernel/silen-kbuild"
readonly INSTALLER_SCRIPT="$PROJECT_ROOT/installer/build-installer.sh"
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
  bootstrap   Build the cross toolchain and sysroot
  kernel      Build the Linux kernel (see kernel/silen-kbuild)
  spk         Compile the pinned SPK submodule
  packages    Build the first command-line packages with SPK
  installer   Build the Qt6 installer (implementation pending)
  iso         Build the live ISO (also available as make iso)
  all         Build the live ISO and its prerequisites
  clean       Remove generated data under out/ only
  help        Show this help

Generated files stay under:
  out/work/  out/rootfs/  out/packages/  out/installer/  out/iso/  out/logs/
EOF
}

init_output_tree() {
    local dir
    for dir in "$OUT_DIR" "$OUT_DIR/work" "$OUT_DIR/rootfs" "$OUT_DIR/packages" "$OUT_DIR/installer" "$OUT_DIR/iso" "$LOG_DIR"; do
        [[ "$(realpath -m -- "$dir")" == "$dir" ]] || die "unsafe output directory: $dir"
        mkdir -p -- "$dir"
    done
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
    require_commands podman curl sha512sum
    run_component "$BOOTSTRAP_SCRIPT" "$@"
}

cmd_kernel() {
    local -a args=("$@")
    log "stage: kernel"
    require_commands podman curl gpg gpgv xz
    if ((${#args[@]} == 0)); then
        args=(latest)
    fi
    run_component "$KERNEL_SCRIPT" "${args[@]}"
}

cmd_spk() {
    local go="${GO:-go}" expected
    require_commands git
    expected="$(git -C "$PROJECT_ROOT" ls-files --stage -- spk | awk '$1 == "160000" {print $2}')"
    [[ -n "$expected" ]] || die "missing SPK submodule pin"
    if [[ ! -f "$PROJECT_ROOT/spk/go.mod" ]]; then
        git -C "$PROJECT_ROOT" submodule update --init -- spk
    fi
    [[ "$(git -C "$PROJECT_ROOT/spk" rev-parse HEAD)" == "$expected" ]] ||
        die "SPK revision differs from the pin. Run git submodule update -- spk."
    [[ -z "$(git -C "$PROJECT_ROOT/spk" status --porcelain --untracked-files=normal)" ]] ||
        die "SPK submodule has local changes"
    mkdir -p "$OUT_DIR/work/go-cache" "$OUT_DIR/work/go-mod"
    if command -v "$go" >/dev/null; then
        (
            cd -- "$PROJECT_ROOT/spk"
            GOCACHE="$OUT_DIR/work/go-cache" GOMODCACHE="$OUT_DIR/work/go-mod" \
                CGO_ENABLED=0 GOOS=linux GOARCH=amd64 "$go" build -trimpath -o "$OUT_DIR/work/spk" .
        )
    else
        require_commands podman
        [[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] ||
            die "rootless Podman is required"
        podman run --rm --pull=never --cap-drop=ALL --security-opt no-new-privileges \
            --security-opt label=disable --userns=keep-id --user "$(id -u):$(id -g)" \
            -v "$PROJECT_ROOT/spk:/spk:ro" -v "$OUT_DIR/work:/output:rw" -w /spk \
            --env GOCACHE=/output/go-cache --env GOMODCACHE=/output/go-mod \
            --env CGO_ENABLED=0 --env GOOS=linux --env GOARCH=amd64 \
            "${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}" \
            go build -buildvcs=false -trimpath -o /output/spk .
    fi
}

cmd_packages() {
    log "stage: packages"
    [[ -n "${SPK_BUILD_IMAGE:-}" ]] || die "set SPK_BUILD_IMAGE to a verified Silen build image digest"
    cmd_spk
    local name scratch
    scratch="$(mktemp -d "$OUT_DIR/work/package-recipes-XXXXXXXX")"
    mkdir "$scratch/tmp"
    for name in hello fastfetch vim nano tree; do
        mkdir "$scratch/$name"
        cp -- "$PACKAGES_REPO/extra/$name/SPKBUILD" "$scratch/$name/"
        (
            cd -- "$scratch/$name"
            TMPDIR="$scratch/tmp" "$OUT_DIR/work/spk" build
        ) || die "package build failed. Logs and staged files are in $scratch"
    done
    local archive
    for archive in "$scratch"/*/*.spk; do
        "$OUT_DIR/work/spk" verify "$archive"
    done
    for archive in "$scratch"/*/*.spk; do
        mv -T -- "$archive" "$OUT_DIR/packages/${archive##*/}"
    done
    rm -rf -- "$scratch"
}

cmd_installer() {
    log "stage: installer"
    run_component "$INSTALLER_SCRIPT" "$@"
}

cmd_iso() {
    (($# == 0)) || die "use make iso"
    log "stage: iso"
    require_commands git tar podman curl gpg gpgv xz python3 flock sha256sum sha512sum
    [[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] ||
        die "rootless Podman is required"
    (
        flock 8
        local image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
        if ! podman run --rm --pull=never --network none --cap-drop=ALL \
            --security-opt no-new-privileges "$image" \
            bash -ec 'for tool in gperf xorriso mksquashfs mformat; do command -v "$tool" >/dev/null; done
                      python3 -c "import jinja2"'; then
            [[ -z "${SILEN_DEV_IMAGE:-}" ]] || die "development image $SILEN_DEV_IMAGE is missing or lacks build tools"
            podman build --build-arg "USER_ID=$(id -u)" -t localhost/silen-dev:trixie \
                -f "$PROJECT_ROOT/config/container/Containerfile" "$PROJECT_ROOT/config/container"
        fi
        cmd_bootstrap
        cmd_kernel
        run_component "$ISO_SCRIPT"
    ) 8>"$OUT_DIR/work/live-iso.lock"
}

cmd_all() {
    cmd_iso "$@"
}

cmd_clean() {
    local real_root real_out target
    real_root="$(realpath -m -- "$PROJECT_ROOT")"
    real_out="$(realpath -m -- "$OUT_DIR")"

    [[ "$real_out" == "$real_root/out" ]] \
        || die "refusing to clean unexpected path: $real_out"

    log "cleaning generated data under $real_out"
    for target in "$OUT_DIR/work" "$OUT_DIR/rootfs" "$OUT_DIR/packages" "$OUT_DIR/installer" "$OUT_DIR/iso" "$OUT_DIR/logs"; do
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
        spk)       cmd_spk "$@" ;;
        packages)  cmd_packages "$@" ;;
        installer) cmd_installer "$@" ;;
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
