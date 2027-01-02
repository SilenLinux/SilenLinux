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

COSMIC, Niri and Hyprland share a Wayland base with Mesa,
XWayland, PipeWire, WirePlumber, SPK, Flatpak and the text installer,
with the graphical installer available from the desktop menu.
Niri starts XWayland through xwayland-satellite. The NVIDIA profiles
add matching driver packages and their own Dracut inputs to COSMIC.
Only live sessions start Install Silen automatically.

Hyprland uses a clean default configuration with Kitty, Fuzzel, Yambar,
Mako and Swaybg. The Qt greeter shares Quickshell with the other Wayland
images. The Hyprland ISO contains no separate desktop shell.
