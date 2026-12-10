# iso/

Bootable image assembly for Silen Linux 2.0.

## Current status

Skeleton only. `build-iso.sh` checks for common tools, logs, and exits with
`ISO implementation pending`. No image is produced.

## Planned pipeline (Codex)

1. Require a validated rootfs, kernel, initramfs (dracut), and GRUB config.
2. Build the UEFI-only El Torito image layout (no legacy BIOS path).
3. Add branding, `os-release`, live-session configuration, and COSMIC session.
4. Generate checksums and a build manifest.
5. Boot the result under QEMU/OVMF and record the test before claiming it works.

The distribution is not bootable until an actual boot test has passed.
