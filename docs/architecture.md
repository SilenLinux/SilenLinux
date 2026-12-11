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

The COSMIC images use Wayland, Mesa, XWayland, PipeWire and WirePlumber.
They share the same base. The NVIDIA profiles add matching driver
packages and their own Dracut inputs. The graphical installer is a
separate milestone.
