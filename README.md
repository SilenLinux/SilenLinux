# Silen Linux

Silen is an independent Linux distribution. It's a rolling release for x86_64
UEFI systems.

SPK can install binary packages into disposable roots. The distribution build
stages are still pending. See [STATUS.md](STATUS.md).

## Target

- glibc, systemd, Bash and a merged `/usr`
- latest stable Linux kernel, GRUB and dracut
- ext4 as the default filesystem
- NetworkManager, PipeWire and WirePlumber
- Wayland and Mesa
- COSMIC desktop
- graphical Qt6 installer
- native Go package manager called SPK
- binary packages with dependency resolution and contributor builds via SPKBUILD
- one rolling package repository

No Fedora or other distro binaries go into the installed system.

## Repos

SilenLinux is the build repo: bootstrap, kernel, installer, ISO, branding and
docs. SPK is the package manager. The packages repo holds recipes.

- <https://github.com/SilenLinux/SilenLinux>
- <https://github.com/SilenLinux/spk>
- <https://github.com/SilenLinux/packages>
- <https://github.com/SilenLinux/silen_fedora> (private 1.x backup)

## Layout

```text
SilenLinux/
├── bootstrap/
├── kernel/
├── installer/
├── iso/
├── config/
├── docs/
├── out/          generated files
├── build.sh
├── STATUS.md
├── CODEX_HANDOFF.md
└── OPENCODE_HANDOFF.md
```

The SPK and packages repos sit next to this one in the workspace.

## Build

```bash
./build.sh bootstrap
./build.sh kernel
./build.sh packages
./build.sh installer
./build.sh iso
./build.sh all
./build.sh clean
./build.sh help
```

The build stages aren't written yet. Only help, clean, the kernel argument
parser and the installer tool check work. Everything else exits with a pending
error. Generated files go to `out/`, and nothing outside it is cleaned.

The Podman container in `config/container` has the compilers and tools. It's
only for development, not the Silen runtime. See
[docs/development-environment.md](docs/development-environment.md).

## Docs

- [Architecture](docs/architecture.md)
- [Build](docs/build.md)
- [Development environment](docs/development-environment.md)
- [Rolling release](docs/rolling-release.md)
- [Milestones](docs/milestones.md)
- [SPK format](docs/spk-format.md)
- [SPKBUILD](docs/spkbuild.md)

The old Fedora 1.x code lives in the private backup and in the existing history.
Only the Fastfetch config and ASCII art were reused.
