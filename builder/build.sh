#!/bin/bash
#
# Silen Linux ISO Build Script
# Builds a bootable Silen Linux live ISO using void-mklive.
#
# Usage: ./build.sh [-- mklive options ...]
#
# Additional options after -- are passed directly to mklive.sh.

set -euo pipefail

# ---------------------------------------------------------------------------
# Determine script directory (supports running from any working directory)
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# ---------------------------------------------------------------------------
# Source configuration
# ---------------------------------------------------------------------------
# shellcheck source=config/iso.conf
. "$SCRIPT_DIR/config/iso.conf"
# shellcheck source=config/packages.conf
. "$SCRIPT_DIR/config/packages.conf"
# shellcheck source=config/services.conf
. "$SCRIPT_DIR/config/services.conf"

# ---------------------------------------------------------------------------
# Paths (all relative to project root, resolved absolutely)
# ---------------------------------------------------------------------------
MKLIVE_DIR="$PROJECT_DIR/$MKLIVE_DIR"
MKLIVE_SCRIPT="$MKLIVE_DIR/$MKLIVE_SCRIPT"
INCLUDE_DIR="$PROJECT_DIR/system/config"
OUTPUT_DIR="$PROJECT_DIR/builder/output"
SPLASH_IMAGE="$PROJECT_DIR/live/branding/splash.png"

# ---------------------------------------------------------------------------
# Terminal output helpers
# ---------------------------------------------------------------------------
info_msg() {
    printf "\033[1m==> %s\033[m\n" "$*"
}

warn_msg() {
    printf "\033[1;33m==> WARNING: %s\033[m\n" "$*" >&2
}

die() {
    printf "\033[1;31m==> ERROR: %s\033[m\n" "$*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Dependency checks
# ---------------------------------------------------------------------------
REQUIRED_TOOLS=(xbps-install xbps-query xbps-reconfigure xbps-uhelper mksquashfs xorriso)

check_dependencies() {
    info_msg "Checking build dependencies..."
    local missing=()
    for tool in "${REQUIRED_TOOLS[@]}"; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            missing+=("$tool")
        fi
    done
    if [ ${#missing[@]} -gt 0 ]; then
        die "Missing required tools: ${missing[*]}. Install them before building."
    fi
    info_msg "All required tools are available."
}

# ---------------------------------------------------------------------------
# Verify configuration files exist
# ---------------------------------------------------------------------------
verify_config() {
    info_msg "Verifying build configuration..."

    if [ ! -f "$MKLIVE_SCRIPT" ]; then
        die "void-mklive script not found: $MKLIVE_SCRIPT"
    fi

    if [ ! -x "$MKLIVE_SCRIPT" ]; then
        die "void-mklive script is not executable: $MKLIVE_SCRIPT"
    fi

    if [ ! -d "$INCLUDE_DIR" ]; then
        die "Include directory not found: $INCLUDE_DIR"
    fi

    if [ ! -f "$SPLASH_IMAGE" ]; then
        die "Splash image not found: $SPLASH_IMAGE"
    fi

    # Validate architecture
    case "$ISO_ARCH" in
        x86_64|i686|aarch64) ;;
        *) die "Unsupported architecture: $ISO_ARCH" ;;
    esac

    info_msg "Configuration verified."
}

# ---------------------------------------------------------------------------
# Main build
# ---------------------------------------------------------------------------
main() {
    # Check for root (required by mklive.sh)
    if [ "$(id -u)" -ne 0 ]; then
        die "This script must be run as root (mklive.sh requires root for chroot/mount operations)."
    fi

    check_dependencies
    verify_config

    # Create output directory
    mkdir -p "$OUTPUT_DIR"

    info_msg "Building Silen Linux ISO..."
    info_msg "  Project:   $ISO_PROJECT"
    info_msg "  Version:   $ISO_VERSION"
    info_msg "  Arch:      $ISO_ARCH"
    info_msg "  Locale:    $ISO_LOCALE"
    info_msg "  Keymap:    $ISO_KEYMAP"
    info_msg "  Output:    $OUTPUT_DIR/$ISO_OUTPUT_FILE"
    info_msg "  Packages:  ${PACKAGES[*]}"
    info_msg "  Services:  ${SERVICES[*]}"

    # mklive.sh uses relative paths (data/, isolinux/, grub/, keys/, dracut/),
    # so it must be invoked from the void-mklive directory.
    cd "$MKLIVE_DIR"

    # Export custom splash image for branding (mklive.sh respects SPLASH_IMAGE env var)
    export SPLASH_IMAGE

    # Convert array args to space-separated strings for mklive.sh
    local pkgs_str
    local svcs_str
    pkgs_str="$(printf '%s ' "${PACKAGES[@]}")"
    svcs_str="$(printf '%s ' "${SERVICES[@]}")"

    # Run void-mklive's mklive.sh
    # Pass any additional user-provided options after --
    set +e
    ./mklive.sh \
        -a "$ISO_ARCH" \
        -T "$ISO_TITLE" \
        -k "$ISO_KEYMAP" \
        -l "$ISO_LOCALE" \
        -i "$INITRAMFS_COMPRESSION" \
        -s "$SQUASHFS_COMPRESSION" \
        -p "$pkgs_str" \
        -S "$svcs_str" \
        -I "$INCLUDE_DIR" \
        -o "$OUTPUT_DIR/$ISO_OUTPUT_FILE" \
        "$@"
    local exit_code=$?
    set -e

    if [ $exit_code -eq 0 ]; then
        info_msg "ISO build completed successfully."
        info_msg "Output: $OUTPUT_DIR/$ISO_OUTPUT_FILE"
        ls -lh "$OUTPUT_DIR/$ISO_OUTPUT_FILE"
    else
        die "ISO build failed with exit code $exit_code"
    fi
}

main "$@"
