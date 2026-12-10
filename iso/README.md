# ISO

`./build.sh iso smoke` creates a diagnostic UEFI ISO and boots it with QEMU and
OVMF in the development container. It uses the Silen kernel and a small test
initramfs. It verifies native SPK operations and runs signed repository
tests over loopback. The image and serial log stay in `out/work/iso/`.

The live image also requires the independent systemd root in `out/rootfs/`
and a matching dracut live initramfs at `out/work/iso/initramfs-KERNELRELEASE.img`.
`./build.sh iso` uses source-built GRUB and the pinned SPK submodule.
Full live boot, login and networking tests are still pending.

Set `SILEN_SMOKE_APPS=1` to test local packages for glibc, ncurses, GNU
Hello, Fastfetch, Tree, Vim and Nano in the diagnostic guest. Place one archive
for each under `out/work/iso/smoke-packages/`. This test installs those
packages into the guest and removes GNU Hello.

Run `make iso` to build and boot-test the diagnostic ISO. It builds the
kernel first if no kernel package exists. After QEMU passes, it writes
`out/iso/silen-diagnostic.iso` and its SHA-256 checksum. Set `JOBS` to
control build parallelism. If several kernel versions are present, keep
only the one you want to use in `out/packages/`.

Run `make live-iso` for the Dracut-based live image once its prerequisites
are available.
