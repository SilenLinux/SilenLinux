# Architecture

This describes the target system. See [Status](../STATUS.md) for what works.

## Platform

Silen is an independent Linux distribution and a rolling release.

- x86_64 only
- UEFI only, no legacy BIOS
- glibc, systemd and a merged `/usr`
- Bash for system scripts and SPKBUILD recipes
- ext4 as the default filesystem
- latest stable Linux kernel, with explicit version selection
- GRUB and dracut

## Desktop

- NetworkManager
- PipeWire and WirePlumber
- Wayland and Mesa
- COSMIC desktop

A basic install should give a working graphical desktop, not just a shell.

## Packages

SPK is the native package manager. It's written in Go and uses the standard
library where practical.

- Binary installs and binary upgrades
- Automatic dependency resolution
- `.spk` files are zstd-compressed tar archives
- Metadata lives in `metadata.toml`
- File hashes live in `manifest.sha256`
- Contributors build binary packages from Bash SPKBUILD recipes in rootless Podman
- One official rolling repository
- Repository indexes use a strict text format, never executable shell
- Signed indexes include the SHA-256 of every binary package

Binary packages will be distributed through GitHub Releases. Source recipes stay
in the packages repo. SPK will build them using a digest-pinned image at
`ghcr.io/silenlinux/build` based on independent Silen. A contributor can use
the same static SPK executable on other x86_64 Linux distributions. Live system
modification is reserved for independent Silen. SPK may manage an explicitly
selected isolated Silen root on another host.

## Installer

The installer is a Qt6 application written in C++. It should support:

- disk selection
- manual or automatic partitioning
- UEFI installation
- ext4 as the default filesystem
- user account and password
- hostname, locale, keyboard layout and timezone
- base system installation
- COSMIC installation
- GRUB installation
- installation progress

The installer is only a directory and pending build stage for now. Codex owns
the implementation.

## Boot

The planned flow:

```text
UEFI firmware
  -> GRUB
    -> Linux kernel + dracut initramfs
      -> systemd
        -> NetworkManager
        -> PipeWire / WirePlumber
        -> COSMIC (Wayland)
```

This is only a plan. We don't call it bootable until it boots on real UEFI or
under OVMF.

## Filesystem

- `/usr` is merged from day one. No split `/bin`, `/sbin` or `/lib`.
- `/etc` holds config and `/var` holds mutable state.
- ext4 is the default root filesystem.
- SPK uses `/etc/spk`, `/var/lib/spk`, `/var/cache/spk` and `/var/log/spk`.
- Build files stay in `out/`.

## Sources

Everything in the installed system is built from pinned sources. No foreign
distro packages. The dev container is only a tool, so don't copy its libraries
into the rootfs.

We only claim reproducible builds after the container, sources and toolchain are
pinned and tested. Recipes need real checksums. No fake binaries, releases or
signatures.

## Repos

- SilenLinux: build scripts, bootstrap, kernel, installer, ISO, branding and docs
- spk: package manager
- packages: recipes
- silen_fedora: archived 1.x tree (private)

## Open questions

- partition layout and encryption defaults
- package and repo signing, and who holds the keys
- mirrors and the GitHub Releases layout
- rollback or snapshot policy
- baseline kernel config and hardware support
