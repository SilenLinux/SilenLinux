# Silen Linux

Silen is an independent rolling release Linux distribution for x86_64 PCs
with UEFI. The project builds its own base system, kernel and package
manager around established upstream software. The current development
workflow can build and boot a diagnostic ISO. The release live image,
desktop and installer are still in development.

## What makes Silen independent

The installed system is assembled from upstream source builds. The
bootstrap creates a Silen cross-toolchain and uses it to build the target
userspace. The development container supplies tools to run the build.
Its Debian packages stay in the development environment.

The Fedora-based Silen variant is a separate project preserved in its
archive. The independent build reuses the Fastfetch configuration and
artwork from that variant. The package database, base system and boot
pipeline belong to independent Silen.

Silen is rolling release, which means the official repository is intended
to move forward as packages are rebuilt and tested. It uses binary
packages for normal installs and upgrades. Source recipes describe how
contributors produce those binaries. Users should be able to install
software without a compiler or build container.

## The base system

The project targets x86_64 and UEFI. GRUB loads the kernel, and systemd
manages userspace. Bash is the system shell. The default filesystem for
installed systems is planned to be ext4.

Silen uses a merged `/usr`. Programs and libraries live under `/usr`, with
compatibility paths such as `/bin`, `/sbin` and `/lib` linking into it.
Configuration belongs in `/etc` and persistent state in `/var`. This lets
upstream software use familiar paths. Release identity is set in
`config/os-release`.

The bootstrap starts with cross Binutils and GCC. It uses Linux API
headers from a verified kernel header package to build glibc. It then
builds Bash, Coreutils, util-linux, systemd, libxcrypt and Shadow and
assembles the merged root in `out/rootfs/`. The bootstrap stages locked
accounts. The authenticated VM test used a temporary guest account.

The kernel builder selects the latest stable upstream version by default.
An explicit version is useful when comparing behavior across releases.
It checks the source signature against a pinned kernel maintainer key,
compiles the kernel and modules in rootless Podman, prepares external
module headers and validates both finished SPK archives. The tested kernel
configuration is aimed at the initial UEFI and QEMU milestone. Physical
hardware coverage still needs testing.

## Building an ISO

Install a rootless Podman setup, GNU Make and the host tools described in
the [development setup](development-environment.md). From a checkout of
the independent Silen tree, build the development image:

```bash
podman build \
  --build-arg USER_ID="$(id -u)" \
  -t localhost/silen-dev:trixie \
  -f config/container/Containerfile config/container
```

Then run:

```bash
JOBS=4 make iso
```

This builds the kernel when there is no kernel package in
`out/packages/`. If several versions are present, keep the desired
kernel package in that directory for the ISO build. The build controller
initializes the pinned SPK Git submodule when needed and compiles SPK from
source.

`make iso` uses GRUB and QEMU with OVMF to test the diagnostic image before
placing these files in `out/iso/`:

```text
silen-diagnostic.iso
silen-diagnostic.iso.sha256
```

The diagnostic guest runs a small test initramfs. It verifies native SPK
operations and signed repository behavior. It shuts down after the tests.
The serial log and working files are under `out/work/iso/`.

Useful build commands:

```bash
./build.sh spk
./build.sh kernel
./build.sh kernel --version VERSION
./build.sh bootstrap
./build.sh iso smoke
make live-iso
```

Replace `VERSION` with an upstream stable kernel version.
`./build.sh iso smoke` leaves its diagnostic image in the working
directory. `make live-iso` runs the separate release-image assembly
path. It requires the staged systemd root and a Dracut initramfs named
`out/work/iso/initramfs-KERNELRELEASE.img`. Automatic generation and an
end-to-end boot of that release profile are pending.

The build stores packages in `out/packages/`, logs in `out/logs/` and
intermediate work in `out/work/`. Keep useful logs before running
`./build.sh clean`, which removes generated build data. See the
[build guide](build.md), [kernel notes](../kernel/README.md) and
[ISO notes](../iso/README.md) for individual stages.

## SPK

SPK is the package manager for Silen. It is written in Go and can be
compiled into a standalone Linux executable. The main repository pins a
revision of the standalone SPK repo as a submodule. This keeps both the
ISO build and independent SPK development on the same implementation.

A `.spk` package is a Zstandard-compressed tar archive. It contains
`metadata.toml`, `manifest.sha256` and a `root/` tree. Metadata describes the
package and its dependencies. The manifest checks each regular file in
the payload. Repository installs also check the archive hash from a
signed index.

```bash
spk sync
spk ls -a
spk search hello
spk info hello
spk get hello
spk ls
spk rm hello
```

These repository commands require configured, signed metadata. Root can
manage the running system on independent Silen when its package manager
marker and release identity are in place. On other distributions,
`spk --root /absolute/path/to/silen-root` supports an explicitly prepared
isolated target. A local archive can be checked with
`spk verify ./package.spk`. Local archive installs require their
dependencies to be installed already.

SPK resolves repository dependencies and rejects cycles. It tracks file
ownership, checks for conflicts and protects required packages from
removal. A transaction lock and journal support recovery when an
operation stops partway through. Package extraction validates paths and
hashes, and removal preserves locally edited configuration files.
Repository records are parsed as data. SPK verifies an Ed25519 signature
before trusting them.

System configuration lives under `/etc/spk/`, installed state under
`/var/lib/spk/` and the system package cache under `/var/cache/spk/`.
Full system upgrades and the official repository publishing pipeline are
pending. The repository checks have been exercised with signed HTTPS
fixtures.

## Recipes and releases

A recipe lives in a package directory as `SPKBUILD`. It includes upstream
source URLs and checksums, separates build dependencies from runtime
dependencies and defines how to build and stage the software.
`spk build` runs recipes in rootless Podman. `spk pack` can turn an
already staged filesystem into a binary archive and verify the result.

Official builds are intended to use a verified, digest-pinned image built
from independent Silen. That image and automatic build dependency
provisioning are still pending. Initial application tests used the
independent cross-toolchain and SPK archives produced from staged
files. The recipes and existing applications are organized in these
folders:

| Folder | Purpose | Examples |
| --- | --- | --- |
| `core/` | Base packages and shared dependencies | ncurses, zlib |
| `extra/` | Optional applications and utilities | GNU Hello, Fastfetch, Vim, Nano, Tree |
| `desktop/` | Graphical stack and desktop recipes | Planned COSMIC components |

The folders share one rolling repository. Published binaries are intended
to live in GitHub Releases. A new signed index should be published after
its referenced binaries are available. See the [rolling repository
design](rolling-release.md) and [SPKBUILD notes](spkbuild.md).

## What has been tested

- The Linux 7.3.8 kernel and its headers built from verified source and
  passed SPK validation. The installed headers built an external kernel
  module in the development environment.
- Source-built GRUB booted the kernel under OVMF in QEMU. The diagnostic
  image ran SPK install and removal checks and signed repository tests.
- A separate authenticated TTY test booted the independent systemd root
  with systemd as PID 1. A disposable user logged in through
  agetty and Shadow. Networkd acquired a DHCPv4 lease and the guest
  resolved an external hostname.
- Native SPK installed and ran GNU Hello, Fastfetch, Tree, Vim and Nano
  in that guest. Fastfetch showed Silen branding, and SPK removed Hello.
- A clean checkout initialized the pinned SPK submodule automatically.
  `make iso` built the diagnostic image, passed its QEMU test and wrote
  a checksum that matched the image.

These checks cover the tested virtual hardware and development images.
Release readiness also needs a boot test of the Dracut-based live image,
installation tests and a verified public repository.

## Desktop and installation plans

The intended desktop uses COSMIC on Wayland, with Mesa for graphics,
NetworkManager for networking and PipeWire with WirePlumber for audio.
The basic desktop is intended to include a file manager, terminal,
settings, text editor, browser and Fastfetch.

The planned installer uses Qt6 and C++. It will guide users through
language and keyboard, timezone, disk selection, partitioning and account
setup. Before it changes a disk, it will show the selected device and
proposed changes and ask for confirmation. The default UEFI layout uses
an EFI System Partition and an ext4 root. Installer development and
desktop integration are later milestones.

## Repositories

- [SilenLinux](https://github.com/SilenLinux/SilenLinux) contains the
  bootstrap, kernel and ISO tools, configuration and project docs.
- [SPK](https://github.com/SilenLinux/spk) contains the standalone
  package manager, package format and tests.
- [Packages](https://github.com/SilenLinux/packages) contains the source
  recipes and contribution guide.

See the [milestones](milestones.md) for the development order and
[AGENTS.md](../AGENTS.md) for local contribution rules.
