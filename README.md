# Silen Linux 2.0 — Event Horizon

Silen Linux is an independent, rolling-release Linux distribution for x86_64
UEFI systems. Version 2.0 “Event Horizon” replaces the Fedora-based 1.x
prototype with a distribution built from its own toolchain, kernel, packages,
and installer.

> **Status: foundation only — not bootable.** No toolchain, kernel package,
> installed system, ISO, or working package manager exists yet. Every stage
> reports “implementation pending” instead of faking success. See
> [STATUS.md](STATUS.md) and [OPENCODE_HANDOFF.md](OPENCODE_HANDOFF.md).

## Target architecture

| Component | Decision |
| --- | --- |
| Base | Independent; glibc, merged `/usr`, no foreign binary packages |
| Release model | Rolling release, started at 2.0 |
| Architecture | x86_64, UEFI only |
| Init / services | systemd |
| Kernel | Linux, built by `silen-kbuild` |
| Bootloader | GRUB |
| Initramfs | dracut |
| Networking | NetworkManager |
| Audio | PipeWire with WirePlumber |
| Graphics | Wayland, Mesa |
| Desktop | COSMIC |
| Packages | Native SPK format, Zstandard-compressed tar |
| Build recipes | Bash-based SPKBUILD |

## Repositories

The workspace contains three sibling repositories plus the archived 1.x tree:

```text
workspace/
├── SilenLinux/   orchestration, bootstrap, kernel, ISO, branding, docs
├── spk/          native package manager (C++ / CMake)
├── packages/     SPKBUILD recipes and channel policy
└── silen_fedora/ archived Fedora-based 1.x (private GitHub backup)
```

- SilenLinux: <https://github.com/SilenLinux/SilenLinux> (branch `event-horizon`)
- SPK: <https://github.com/SilenLinux/spk>
- Packages: <https://github.com/SilenLinux/packages>
- 1.x backup: <https://github.com/SilenLinux/silen_fedora> (private)

## Main project layout

```text
SilenLinux/
├── bootstrap/     independent base-system construction
├── kernel/        silen-kbuild entry point and integration points
├── iso/           UEFI-only image assembly
├── config/        os-release, Fastfetch, container, future system config
├── docs/          architecture, build, release, milestones
├── out/           generated only: work, rootfs, packages, iso, logs
├── build.sh       build controller
├── STATUS.md
└── OPENCODE_HANDOFF.md
```

## Build controller

```bash
./build.sh bootstrap   # pending
./build.sh kernel      # pending (dispatches to kernel/silen-kbuild)
./build.sh packages    # pending
./build.sh iso         # pending
./build.sh all         # runs all stages; stops at the first failure
./build.sh clean       # removes only verified paths under out/
./build.sh help
```

Generated files stay under `out/work/`, `out/rootfs/`, `out/packages/`,
`out/iso/`, and `out/logs/`. Nothing outside `out/` is cleaned.

Use the Podman development environment described in
[docs/development-environment.md](docs/development-environment.md). It has the
C/C++, Rust, CMake, Meson, Ninja, Git, and kernel build tools. Its distribution
is not the Silen runtime base.

## Documentation

- [Architecture](docs/architecture.md)
- [Build interface](docs/build.md)
- [Development environment](docs/development-environment.md)
- [Rolling-release strategy](docs/rolling-release.md)
- [Milestones](docs/milestones.md)
- [SPK format](docs/spk-format.md)
- [SPKBUILD format](docs/spkbuild.md)

## History

The Fedora-based Silen Linux 1.x implementation is preserved in full at
`SilenLinux/silen_fedora` (private) and on the existing `main` branch history.
The independent implementation is developed on `event-horizon`. No Fedora
installer, package script, or distribution configuration is reused apart from
the Fastfetch configuration and Silen ASCII art in `config/fastfetch/`.
