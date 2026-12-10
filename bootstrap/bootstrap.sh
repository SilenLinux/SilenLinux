#!/usr/bin/env bash
#
# Silen Linux 2.0 bootstrap stage — foundation stub.
#
# The real bootstrap will construct an independent glibc/systemd base without
# Fedora or any other distribution's binary packages. That implementation is
# owned by Codex. This stub intentionally fails instead of pretending to build.

set -euo pipefail

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
readonly OUT_DIR="$PROJECT_ROOT/out"
readonly LOG_DIR="$OUT_DIR/logs"

mkdir -p "$OUT_DIR/work" "$OUT_DIR/rootfs" "$LOG_DIR"
LOG_FILE="$LOG_DIR/bootstrap-$(date -u +%Y%m%dT%H%M%SZ)-$$.log"
: >"$LOG_FILE"

log() {
    local line
    line="[$(date -u +%Y-%m-%dT%H:%M:%SZ)] bootstrap: $*"
    printf '%s\n' "$line"
    printf '%s\n' "$line" >>"$LOG_FILE"
}

die() {
    log "ERROR: $*"
    exit 1
}

log "Silen Linux 2.0 bootstrap stage"
log "project root: $PROJECT_ROOT"

for tool in podman buildah; do
    if command -v "$tool" >/dev/null 2>&1; then
        log "found tool: $tool"
    else
        log "warning: $tool not found on this host"
    fi
done

log "independent toolchain bootstrap is not implemented yet"
log "planned integration points: source pins, toolchain stage 0/1, temporary"
log "  sysroot, glibc, systemd, merge-/usr assembly, rootfs validation"
log "see docs/architecture.md and OPENCODE_HANDOFF.md; Codex owns this task"
die "bootstrap implementation pending (Codex): no rootfs was produced"
