# bootstrap

This builds the base system from scratch: toolchain, glibc, systemd and the
first rootfs.

Skeleton only. `bootstrap.sh` logs its tools and exits with a pending error.
It doesn't create a rootfs.

## Plan for Codex

1. Pin every source and toolchain component.
2. Build a stage-0 toolchain, then a stage-1 toolchain against the new sysroot.
3. Build glibc and a matching systemd with `/usr` merged from the start.
4. Add Linux headers, util-linux, kmod, dracut, GRUB, NetworkManager,
   PipeWire/WirePlumber tools and SPK.
5. Check the file list, loader, systemd units and foreign packages before the
   ISO stage.

No Fedora or other distro packages go into the installed system. The dev
container isn't a runtime base.
