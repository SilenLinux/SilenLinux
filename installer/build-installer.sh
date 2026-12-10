#!/usr/bin/env bash
# Qt6 installer build entry point. Implementation pending.

set -euo pipefail

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
readonly OUT_DIR="$PROJECT_ROOT/out"
readonly LOG_DIR="$OUT_DIR/logs"

mkdir -p "$OUT_DIR/installer" "$LOG_DIR"
LOG_FILE="$LOG_DIR/installer-$(date -u +%Y%m%dT%H%M%SZ)-$$.log"
: >"$LOG_FILE"

log() {
    local line
    line="[$(date -u +%Y-%m-%dT%H:%M:%SZ)] installer: $*"
    printf '%s\n' "$line"
    printf '%s\n' "$line" >>"$LOG_FILE"
}

die() {
    log "ERROR: $*"
    exit 1
}

log "Silen Linux installer stage"
log "project root: $PROJECT_ROOT"

for tool in cmake ninja pkg-config; do
    if command -v "$tool" >/dev/null 2>&1; then
        log "found tool: $tool"
    else
        log "warning: $tool not found on this host"
    fi
done

if command -v pkg-config >/dev/null 2>&1; then
    if pkg-config --exists Qt6Core; then
        log "found Qt6 development files"
    else
        log "warning: Qt6 development files not found"
    fi
fi

log "installer implementation is pending"
log "planned features: disk selection, partitioning, UEFI, ext4, user setup,"
log "  locale, timezone, base system, COSMIC, GRUB and progress"
die "installer implementation pending (Codex): no installer was produced"
