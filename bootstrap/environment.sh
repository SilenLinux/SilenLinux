#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
die() { printf 'build: %s\n' "$*" >&2; exit 1; }

prepare() {
    local dir key current
    for dir in "$out" "$out/work" "$out/cache" "$out/logs" "$out/packages" "$out/iso"; do
        [[ "$(realpath -m -- "$dir")" == "$dir" && ! -L "$dir" ]] || die "unsafe output path $dir"
        mkdir -p -- "$dir"
    done
    [[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] ||
        die "rootless Podman is required"
    if [[ "$SILEN_DEV_IMAGE" != "$SILEN_DEFAULT_DEV_IMAGE" ]]; then
        podman image exists "$SILEN_DEV_IMAGE" || die "development image $SILEN_DEV_IMAGE is missing"
        return
    fi
    key="$( { sha256sum < "$project/config/Containerfile"; id -u; } | sha256sum | cut -d' ' -f1)"
    current="$(podman image inspect --format '{{index .Labels "org.silenlinux.dev-inputs"}}' "$SILEN_DEV_IMAGE" 2>/dev/null || true)"
    if [[ "$current" != "$key" ]]; then
        printf 'Building the development image\n'
        podman build --build-arg "USER_ID=$(id -u)" --label "org.silenlinux.dev-inputs=$key" \
            -t "$SILEN_DEV_IMAGE" -f "$project/config/Containerfile" "$project/config"
    else
        printf 'Using the development image\n'
    fi
}

run() {
    local memory
    memory="$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)"
    if [[ -z "${JOBS:-}" ]]; then
        JOBS=$((memory / 1572864))
        (( JOBS >= 1 )) || JOBS=1
        (( JOBS <= $(nproc) )) || JOBS=$(nproc)
        (( JOBS <= 4 )) || JOBS=4
    fi
    [[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || die "JOBS must be a positive integer"
    export JOBS
    exec "$@"
}

clean() {
    [[ "$(realpath -m -- "$out")" == "$out" && ! -L "$out" ]] || die "unsafe output path $out"
    [[ -d "$out" ]] || return 0
    python3 - "$out" <<'PY'
import os
import re
import sys

out = os.fsencode(sys.argv[1])
with open("/proc/self/mountinfo", "rb") as mounts:
    for line in mounts:
        target = re.sub(rb"\\([0-7]{3})", lambda m: bytes([int(m[1], 8)]), line.split()[4])
        if target == out or target.startswith(out + b"/"):
            sys.exit(f"Refusing to clean mounted output path {os.fsdecode(target)}")
PY
    if [[ "$1" == distclean ]]; then
        rm -rf --one-file-system -- "$out"
        return
    fi
    local dir
    for dir in "$out/work" "$out/work/"{kernel,bootstrap,iso} "$out/iso"; do
        [[ "$(realpath -m -- "$dir")" == "$dir" && ! -L "$dir" ]] || die "unsafe cleanup path $dir"
    done
    shopt -s nullglob
    rm -rf --one-file-system -- \
        "$out/work/kernel"/build-* "$out/work/bootstrap"/{binutils-build-,gcc-build-,cxx-build-,cxx-test-,glibc-build-,headers-,userland-build-,runtime-build-,auth-build-,session-build-,rootfs-,network-build-,network-manager-build-,terminal-build-,dracut-tools-}* \
        "$out/work/iso"/{grub-build-,keys-,live-,smoke-,dracut-check-}* "$out/work/iso/previous-images" \
        "$out/work"/{live-test-,package-recipes-,spk-build-,firmware-}* \
        "$out/iso"/{silen-diagnostic,silen-tty-test}.iso{,.sha256}
}

resources() {
    local disk memory
    disk="$(df -Pk -- "$out" | awk 'NR == 2 {print $4}')"
    memory="$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)"
    (( disk >= $1 * 1048576 )) || die "at least $1 GiB of free space under out/ is required for this build"
    (( memory >= 1572864 )) || die "at least 1.5 GiB of available RAM is required for this build"
}

case "$1" in
    prepare) prepare ;;
    run) shift; run "$@" ;;
    resources) resources "$2" ;;
    clean|distclean) clean "$1" ;;
    *) die "unknown command $1" ;;
esac
