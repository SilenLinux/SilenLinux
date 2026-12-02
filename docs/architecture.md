# Architecture

Fedora supplies the kernel, systemd, SELinux policy, RPM database, DNF, XWayland, graphics, firmware and applications. Silen supplies the live configuration, splash, SDDM theme, session bindings, target defaults and three RPMs for the instantOS tools. The Fedora release RPM remains installed for RPM and DNF compatibility, but the installed system generates both `/etc/os-release` and `/usr/lib/os-release` as Silen identity (`ID=silen`, `ID_LIKE=fedora`, preserved `VERSION_ID`).

| Directory | Contents |
| --- | --- |
| `branding/` | Original Silen artwork, Fastfetch logo, Plymouth script theme, and SDDM login theme |
| `builder/config/` | Fedora package selection, locked RPM checksums, and UEFI menu |
| `builder/` | DNF fetch, RPM build, isolated compose, and publication |
| `desktop/instantwm/` | Wayland session entry, launch script, and current upstream TOML bindings |
| `system/config/` | Live filesystem defaults copied into the installroot |
| `system/target/` | Installed-system defaults, locale/DNS files, EFI sync, and finalization helpers |
| `packages/` | RPM spec and checksums for official instantOS releases |
| `scripts/` | OVMF end-to-end desktop test |
| `builder/output/` | Local build logs, successful images, and VM evidence |

The ISO has an El Torito UEFI entry and an appended GPT EFI System Partition containing standalone GRUB. GRUB loads Fedora's kernel and generic dracut initramfs. Fedora's dmsquash-live module locates the volume labeled `SILEN_LIVE` and mounts its compressed EROFS tree. An in-memory OverlayFS supplies writable state. Boot diagnostics are available from the second GRUB entry.

The session uses SDDM live autologin, the upstream native DRM Wayland backend and the Fedora graphics stack and XWayland. The session starts the polkit agent, imports the display environment for D-Bus activation and fits the supplied artwork to the desktop. PipeWire and WirePlumber run as user services. NetworkManager manages networking and systemd-resolved provides DNS.

The ISO uses an unsigned standalone EFI application and is intended for standard UEFI with Secure Boot off.

The Qt installer runs as the live user. Its fixed-action polkit helper accepts validated installation data on standard input and delegates storage and payload installation to Anaconda. The installed configuration tree is assembled from named source files and `system/target` before live-only settings are applied. Anaconda is marked as a live OS after its CLI options are parsed, so its exit handler returns to the live desktop instead of rebooting automatically. The installed system gets a searchable timezone selection, English/German/French language support, systemd-resolved DNS fallback, a Silen SDDM theme, a Silen `/etc/issue`, and an idempotent EFI boot-entry synchronizer that only adds or relabels Silen-owned entries and leaves other firmware entries intact. See [installer development](../installer/README.md).
