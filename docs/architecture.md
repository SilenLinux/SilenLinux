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

COSMIC, Umbriel, Niri and Hyprland share a Wayland base with Mesa,
XWayland, PipeWire, WirePlumber, SPK, Flatpak and the Qt installer.
Niri starts XWayland through xwayland-satellite. The NVIDIA profiles
add matching driver packages and their own Dracut inputs to COSMIC.
Only live sessions start Install Silen automatically.

Hyprland ships with the end-4 Quickshell desktop as the live default. The
payload uses Silen packages for fonts, themes, Quickshell and the Python
environment. Fresh Hyprland keeps a separate minimal configuration.
Optional end-4 features without Silen packages, such as EasyEffects,
GeoClue, Bluetooth management, OCR, screen recording and video wallpapers,
are disabled or show a clear message instead of blocking startup.
