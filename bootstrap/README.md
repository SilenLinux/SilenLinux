# bootstrap/

Independent base-system construction for Silen Linux 2.0.

## Current status

Skeleton only. `bootstrap.sh` logs its environment and exits with
`bootstrap implementation pending`. It never produces a rootfs.

## Planned integration points (Codex)

1. Pin every source archive and toolchain component by version and SHA-256.
2. Build a stage-0 toolchain, then a stage-1 toolchain against the new sysroot.
3. Build glibc and a matching systemd, keeping `/usr` merged from the start.
4. Assemble a base rootfs with Linux headers, util-linux, kmod, dracut, GRUB,
   NetworkManager, PipeWire/WirePlumber tooling, and SPK.
5. Validate the rootfs (file inventory, dynamic loader, systemd units, no
   foreign distribution packages) before handing it to the ISO stage.

No Fedora or other distribution binary packages may enter the installed
system. The development container is not a runtime base.
