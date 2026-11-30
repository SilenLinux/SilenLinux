# Architecture

Fedora supplies the kernel, systemd, SELinux policy, RPM database, DNF, Xorg, graphics, firmware and applications. Silen supplies the live configuration, splash, session bindings and three RPMs for the instantOS tools. The Fedora release RPM and its upstream identity remain installed. An `/etc/os-release` override identifies the running remix and its Fedora base.

| Directory | Contents |
| --- | --- |
| `branding/` | Original Silen artwork, Fastfetch logo, and Plymouth script theme |
| `builder/config/` | Fedora package selection, locked RPM checksums, and UEFI menu |
| `builder/` | DNF fetch, RPM build, isolated compose, and publication |
| `desktop/instantwm/` | X session entry, launch script, and current upstream TOML bindings |
| `system/config/` | Live filesystem defaults copied into the installroot |
| `packages/` | RPM spec and checksums for official instantOS releases |
| `scripts/` | OVMF end-to-end desktop test |
| `builder/output/` | Local build logs, successful images, and VM evidence |

The ISO has an El Torito UEFI entry and an appended GPT EFI System Partition containing standalone GRUB. GRUB loads Fedora's kernel and generic dracut initramfs. Fedora's dmsquash-live module locates the volume labeled `SILEN_LIVE` and mounts its compressed EROFS tree. An in-memory OverlayFS supplies writable state. Boot diagnostics are available from the second GRUB entry.

The session uses LightDM's PAM autologin, the upstream X11 backend and the Fedora graphics stack. The session starts the polkit agent, imports the display environment for D-Bus activation and fits the supplied artwork to the desktop. PipeWire and WirePlumber run as user services. NetworkManager manages networking and systemd-resolved provides DNS.

The ISO uses an unsigned standalone EFI application and is intended for standard UEFI with Secure Boot off.
