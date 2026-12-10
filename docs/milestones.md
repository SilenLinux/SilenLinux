# Milestones

Each milestone starts only after the previous one is actually done.

## M0: Foundation

Done. Repos, build controller, specs, branding, backup and handoff.

## M1: Toolchain

Pinned source manifest, container digest, stage-0 and stage-1 compiler.

## M2: Base rootfs

glibc, systemd, merged `/usr`, no foreign packages, validation pass.

## M3: Kernel

Pinned source, verified signature, latest stable config, modules, headers and an
SPK package.

## M4: SPK

Go package manager, `.spk` read and write, metadata, manifest checks, install,
remove, query, dependency resolution and repository index parsing.

## M5: Desktop

COSMIC, Wayland, Mesa, PipeWire/WirePlumber and NetworkManager.

## M6: Installer and ISO

Qt6 installer with UEFI install, ext4, user setup, base and COSMIC install, and
GRUB. The ISO boots under OVMF.

## M7: Rolling release

One rolling repository, signed metadata, reproducible builds and upgrades.

## Rules

- Don't claim bootable without a boot test.
- Don't publish fake binaries, checksums or signatures.
- Keep `STATUS.md` and the handoff honest.
