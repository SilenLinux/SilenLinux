# Architecture

Fedora supplies the kernel, systemd, SELinux policy, RPM database, DNF, XWayland, graphics, firmware and applications. Silen supplies the live configuration, splash, SDDM theme, session bindings, target defaults and RPMs for the desktop tools. The Fedora release RPM remains installed for RPM and DNF compatibility, but the installed system generates both `/etc/os-release` and `/usr/lib/os-release` as Silen identity (`ID=silen`, `ID_LIKE=fedora`, preserved `VERSION_ID`).

| Directory | Contents |
| --- | --- |
| `branding/` | Original Silen artwork, Fastfetch logo, Plymouth script theme, and SDDM login theme |
| `builder/config/` | Fedora package selection, locked RPM checksums, and UEFI menu |
| `builder/` | DNF fetch, RPM build, isolated compose, and publication |
| `desktop/instantwm/` | Wayland session entry, launch script, and TOML bindings |
| `desktop/instantwm-source/` | Licensed InstantWM source snapshot and Cargo lockfile |
| `desktop/nocturne-launcher/` | Nocturne source and Cargo lockfile |
| `system/config/` | Live filesystem defaults copied into the installroot |
| `system/target/` | Installed-system defaults, locale/DNS files, EFI sync, and finalization helpers |
| `packages/` | RPM spec and checksums for official instantOS releases |
| `scripts/` | OVMF end-to-end desktop test |
| `builder/output/` | Local build logs, successful images, and VM evidence |

The ISO has an El Torito UEFI entry and an appended GPT EFI System Partition containing standalone GRUB. GRUB loads Fedora's kernel and generic dracut initramfs. Fedora's dmsquash-live module locates the volume labeled `SILEN_LIVE` and mounts its compressed EROFS tree. An in-memory OverlayFS supplies writable state. Boot diagnostics are available from the second GRUB entry.

The session uses SDDM live autologin, the upstream native DRM Wayland backend and the Fedora graphics stack and XWayland. The session starts the polkit agent, imports the display environment for D-Bus activation and fits the supplied artwork to the desktop. PipeWire and WirePlumber run as user services. NetworkManager manages networking and publishes link DNS to systemd-resolved. Finalization restores the SELinux label of the target root so systemd-resolved can start under enforcing policy. On the installed system, the resolver stub owns `/etc/resolv.conf`. A NetworkManager dispatcher supplies backup resolvers after the connection’s DNS servers on Ethernet and Wi-Fi default links, with address families constrained by available routes.

Nocturne is built for both the live desktop and the installed system. The source and Cargo lockfile come from upstream commit `871af24c64ce0d265f11dc819d1d5a81bf3d7388`. Upstream declares MIT in its README. Silen includes the MIT text and defaults terminal applications to Foot. The builder vendors locked crates into the source RPM so rpmbuild can work offline, and the binary RPM derives its GTK dependencies from the compiled executable. InstantWM uses the launcher at Super+Space and Super+D.

Replace `branding/wallpapers/default.png` before building to change the desktop and SDDM background. Additional PNGs in that directory are installed alongside it in `/usr/share/backgrounds/silen/`. Plymouth still uses `branding/plymouth/splash.png`, and the installer artwork remains in `branding/plymouth/installer-pic.png`.

The InstantWM session initializes the standard XDG user directories as the desktop user before launching applications. Fedora’s `xdg-user-dirs-update` translates the defaults using the session locale and writes `~/.config/user-dirs.dirs`. The session and Fedora user service skip homes with an existing configuration.

The ISO uses an unsigned standalone EFI application and is intended for standard UEFI with Secure Boot off.

The Qt installer runs as the live user. Its fixed-action polkit helper validates the confirmed disk's name, serial and kernel disk sequence before delegating partitioning and package installation to Anaconda. Anaconda uses the supplied Kickstart in live OS mode with automatic reboot disabled. The installer copies the installed-system defaults from named sources and `system/target`, including systemd-resolved DNS fallback, the SDDM theme and Silen's login banner.

The helper hashes the administrator password with Fedora's libxcrypt and passes only the yescrypt hash through a root-private Kickstart. Anaconda's Users module restores the target account database's SELinux labels before writing passwords. The final verification checks the installed hash, root lock, home ownership and administrator privileges before reporting success.

The installer selects the EFI System Partition on the installation disk. The sync service matches known Anaconda, Fedora and Silen shim entries by the mounted ESP’s GPT partition identity and loader path. It keeps the installation’s existing position in BootOrder when present and appends the entry otherwise. New registrations use Fedora’s package-managed shim path with the Silen Linux label. The service also keeps shim’s fallback label and the existing Silen EFI files synchronized across package updates. A kernel-install hook restores the release identity before Fedora generates boot menu entries.
