# iso

Bootable image assembly.

Skeleton only. `build-iso.sh` checks for common tools and exits with a pending
error. No image is produced.

## Plan for Codex

1. Require a tested rootfs, kernel, dracut initramfs and GRUB config.
2. Build a UEFI-only El Torito image. No legacy BIOS path.
3. Add branding, `os-release`, the live session and COSMIC.
4. Generate checksums and a build manifest.
5. Boot it under QEMU/OVMF and record the result.

The distro isn't bootable until a real boot test passes.
