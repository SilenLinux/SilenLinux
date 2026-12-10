# Architecture

This document records target decisions and boundaries. It is not a build
manual and it does not claim that any component works yet.

## Goals

Silen Linux 2.0 is an independent, rolling-release x86_64 distribution:

- UEFI only, GRUB, dracut, Linux kernel
- glibc, systemd, merged `/usr`
- NetworkManager, PipeWire + WirePlumber
- Wayland, Mesa, COSMIC desktop
- Native SPK package manager and SPKBUILD recipes
- No Fedora or other distribution binary packages in the installed system

## Proposed boot flow

```text
UEFI firmware
  └── GRUB (EFI)
        └── Linux kernel + dracut initramfs
              └── systemd
                    ├── NetworkManager
                    ├── PipeWire / WirePlumber
                    └── COSMIC session (Wayland)
```

Every link above is a target, not a verified result. A boot claim requires an
actual UEFI boot test.

## Filesystem model

- `/usr` is merged from the beginning; no split `/bin`, `/sbin`, or `/lib`.
- `/etc` holds host configuration, `/var` holds mutable state.
- SPK state lives in `/var/lib/spk`, cache in `/var/cache/spk`, logs in
  `/var/log/spk`, and configuration/repositories in `/etc/spk` and
  `/etc/spk/repos.d`.
- Generated build data stays under the source workspace `out/` tree.

## Source and package policy

- The bootstrap toolchain, glibc, systemd, kernel, and userland are built from
  pinned sources; no foreign distribution packages are installed.
- The development container is not part of the runtime and must not supply
  libraries or binaries to the installed system.
- Reproducibility is only claimed after container digests, source archives,
  and toolchain versions are pinned and verified.
- Package recipes must carry verified source checksums. No invented checksums,
  fake binaries, fake releases, or fake signatures.

## Repository responsibilities

| Repository | Responsibility |
| --- | --- |
| `SilenLinux` | orchestration, bootstrap, kernel, ISO, branding, docs |
| `spk` | package manager implementation and SPK format tooling |
| `packages` | SPKBUILD recipes, channel policy, package metadata |
| `silen_fedora` | archived Fedora-based 1.x history (private) |

## Open decisions

- Default filesystem and partition layout (UEFI system partition size, root
  filesystem choice)
- Installer design and live-session model
- Package signing, repository metadata signing, and key custody
- Mirroring and GitHub Releases layout for binary packages
- Rollback/snapshot policy for a rolling release
- Baseline kernel configuration and hardware enablement policy
