# installer

The Silen graphical installer. It will be a Qt6 application written in C++.

Nothing is implemented yet. `build-installer.sh` checks the tools and exits
with a pending error. No installer binary is produced.

## Planned features

- Disk selection
- Manual or automatic partitioning
- UEFI installation
- ext4 as the default filesystem
- User account creation and password setup
- Hostname, locale, keyboard layout and timezone
- Base system installation
- COSMIC installation
- GRUB installation
- Installation progress

## Integration

`./build.sh installer` calls `installer/build-installer.sh`. Build files go
under `out/installer/`.

The installer will need a tested rootfs and package set before it can install
anything. It must not reuse Fedora packages or fake a successful install.

Codex owns the installer implementation.
