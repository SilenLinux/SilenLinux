# Milestones

Each milestone starts only after the previous one is actually done.

## M0: Foundation

Done. Repos, build controller, specs, branding, backup and handoff.

## M1: Toolchain

Pinned source manifest, container digest, stage-0 and stage-1 compiler.

## M2: Base rootfs

glibc, systemd, merged `/usr`, no foreign packages, validation pass.

## M3: Kernel

Pinned source, verified signature, config, modules, headers and an SPK package.

## M4: SPK

Read and write `.spk`, metadata, manifest checks, install, remove and query.

## M5: Desktop

COSMIC, Wayland, Mesa, PipeWire/WirePlumber and NetworkManager.

## M6: ISO and installer

UEFI image boots under OVMF. The installer completes a real install.

## M7: Rolling release

Testing/stable channels, signed metadata, reproducible builds and upgrades.

## Rules

- Don't claim bootable without a boot test.
- Don't publish fake binaries, checksums or signatures.
- Keep `STATUS.md` and the handoff honest.
