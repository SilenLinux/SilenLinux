# Architecture

This is what Silen 2.0 should become. None of it is finished.

## Target

Silen 2.0 is a rolling release for x86_64 UEFI machines.

- glibc, systemd and a merged `/usr`
- Linux kernel, GRUB and dracut
- NetworkManager, PipeWire with WirePlumber
- Wayland and Mesa
- COSMIC desktop
- SPK packages and SPKBUILD recipes
- no Fedora or other distro binaries in the installed system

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
- SPK uses `/etc/spk` for config, `/etc/spk/repos.d` for repos, `/var/lib/spk`
  for state, `/var/cache/spk` for downloads and `/var/log/spk` for logs.
- Build files stay in `out/`.

## Sources and packages

Everything in the installed system is built from pinned sources. No foreign
distro packages. The dev container is only a tool, so don't copy its libraries
into the rootfs.

We only claim reproducible builds after the container, sources and toolchain
are pinned and tested.

Recipes need real checksums. No fake binaries, releases or signatures.

## Repos

- SilenLinux: build scripts, bootstrap, kernel, ISO, branding and docs
- spk: package manager
- packages: recipes and channels
- silen_fedora: archived 1.x tree (private)

## Open questions

- default filesystem and partition layout
- installer and live session design
- package and repo signing, and who holds the keys
- mirrors and the GitHub Releases layout
- rollback or snapshot policy
- baseline kernel config and hardware support
