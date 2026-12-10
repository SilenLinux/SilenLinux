# Architecture

Silen is an independent binary rolling release for x86_64 PCs with UEFI.
The base uses glibc, Bash, systemd and a merged `/usr`. An installed system
will use ext4 by default.

UEFI starts GRUB, which loads Linux and its matching Dracut initramfs.
Dracut mounts the live SquashFS with a writable overlay and hands control
to systemd. The overlay lasts for the live session.

The toolchain and the live userspace are built from upstream sources.
The rootless development container provides build tools. Its distro
libraries stay in that container.

The desktop will use COSMIC on Wayland, with Mesa, XWayland, PipeWire and
WirePlumber. The planned graphics profiles share the base and differ in
their driver selection. The graphical installer is a separate milestone.
