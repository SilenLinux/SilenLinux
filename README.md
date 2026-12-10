# Silen Linux 2.0 (Event Horizon)

Silen is an independent rolling release Linux distro for x86_64 UEFI systems.
2.0 is a fresh start after the old Fedora-based 1.x builds.

It's still early. Nothing boots yet. The build stages are skeletons and fail
with an "implementation pending" error. See [STATUS.md](STATUS.md).

## Target

- glibc, systemd and a merged `/usr`
- Linux kernel, GRUB and dracut
- NetworkManager, PipeWire, WirePlumber, Wayland and Mesa
- COSMIC desktop
- our own SPK package manager and SPKBUILD recipes
- no Fedora packages in the installed system

## Repos

SilenLinux is the build repo: bootstrap, kernel, ISO, branding and docs.
spk is the package manager. packages holds recipes. The old 1.x tree is kept
in silen_fedora (private).

- <https://github.com/SilenLinux/SilenLinux> (`event-horizon` branch)
- <https://github.com/SilenLinux/spk>
- <https://github.com/SilenLinux/packages>
- <https://github.com/SilenLinux/silen_fedora> (private)

## Layout

```text
SilenLinux/
├── bootstrap/
├── kernel/
├── iso/
├── config/
├── docs/
├── out/          generated files
├── build.sh
├── STATUS.md
└── OPENCODE_HANDOFF.md
```

The spk and packages repos sit next to this one in the workspace.

## Build

```bash
./build.sh bootstrap
./build.sh kernel
./build.sh packages
./build.sh iso
./build.sh all
./build.sh clean
./build.sh help
```

The build stages aren't written yet. Only help, clean and the kernel argument
parser work. Everything else exits with a pending error. Generated files go to
`out/`, and nothing outside it is cleaned.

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

The Fedora 1.x code lives in silen_fedora and in the main branch history. New
work happens on `event-horizon`. Only the Fastfetch config and ASCII art were
kept from 1.x.
