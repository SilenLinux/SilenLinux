#!/usr/bin/env bash
#
# Silen Linux 2.0 ISO stage — foundation stub.
#
# ISO assembly depends on a validated rootfs, kernel, initramfs, and GRUB
# configuration produced by the other stages. This stub fails explicitly
# rather than emitting a misleading or non-bootable image.

set -euo pipefail

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
readonly OUT_DIR="$PROJECT_ROOT/out"
readonly LOG_DIR="$OUT_DIR/logs"

mkdir -p "$OUT_DIR/work" "$OUT_DIR/iso" "$LOG_DIR"
LOG_FILE="$LOG_DIR/iso-$(date -u +%Y%m%dT%H%M%SZ)-$$.log"
: >"$LOG_FILE"

log() {
    local line
    line="[$(date -u +%Y-%m-%dT%H:%M:%SZ)] iso: $*"
    printf '%s\n' "$line"
    printf '%s\n' "$line" >>"$LOG_FILE"
}

die() {
    log "ERROR: $*"
    exit 1
}

log "Silen Linux 2.0 ISO stage"
log "project root: $PROJECT_ROOT"

for tool in xorriso mksquashfs grub-mkrescue; do
    if command -v "$tool" >/dev/null 2>&1; then
        log "found tool: $tool"
    else
        log "warning: $tool not found on this host"
    fi
done

log "ISO assembly is not implemented yet"
log "prerequisites: validated rootfs, kernel, initramfs, GRUB config,"
log "  UEFI El Torito layout, and a boot smoke test in QEMU/OVMF"
die "ISO implementation pending (Codex): no ISO was produced"
