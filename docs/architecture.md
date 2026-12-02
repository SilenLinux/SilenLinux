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

The Qt installer runs as the live user. Its fixed-action polkit helper validates the confirmed disk's name, serial and kernel disk sequence before delegating partitioning and package installation to Anaconda. Anaconda uses the supplied Kickstart in live OS mode with automatic reboot disabled. The installer copies the installed-system defaults from named sources and `system/target`, including systemd-resolved DNS fallback, the SDDM theme and Silen's login banner.

The helper hashes the administrator password with Fedora's libxcrypt and passes only the yescrypt hash through a root-private Kickstart. Anaconda's Users module restores the target account database's SELinux labels before writing passwords. The final verification checks the installed hash, root lock, home ownership and administrator privileges before reporting success.

The installed system uses an EFI System Partition on the selected disk. The installer appends its Silen firmware entry to the existing BootOrder. The installed sync service refreshes Silen's EFI files and release identity at boot and when the package-managed files change. A kernel-install hook restores the release identity before Fedora generates boot menu entries. Firmware boot preferences can be set in the firmware menu.
