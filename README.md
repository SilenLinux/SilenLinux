# Silen Linux

**Reliable by default. Powerful when you want it.**

Silen is an independent, rolling-release Linux distribution for x86_64 PCs
with UEFI. It is built from upstream sources around its own toolchain,
kernel packages, base system and package manager, rather than being a
remix of another distribution.

## What Silen is

- **Independent base** — glibc, Bash, systemd and a merged `/usr`, built
  from source by the project. There is no parent distribution underneath.
- **Rolling release** — the repository is designed to move forward as
  packages are rebuilt and tested.
- **UEFI and x86_64** — GRUB boots Linux with a Dracut initramfs, and
  systemd manages the running system.
- **Live desktop images** — boot directly into a complete Wayland desktop
  with Mesa graphics, NetworkManager, PipeWire audio and the installer.
- **SPK package manager** — a fast, self-contained package manager with
  signed repository metadata, dependency resolution, file ownership
  tracking and safe transactions.

## Editions

All editions share the same Silen base and include a live session, the
Install Silen application and SPK.

| Edition | Desktop experience |
| --- | --- |
| **COSMIC** | The COSMIC desktop on Wayland, with the COSMIC greeter on first boot after installation. |
| **Niri** | Niri with XWayland via xwayland-satellite. |
| **Hyprland** | Hyprland with a clean default configuration and the Silen graphical login. |
| **Text** | A minimal console-only image. |

Each desktop edition is available in three graphics variants:

- **Standard** — Mesa and open-source graphics drivers.
- **NVIDIA** — Standard plus NVIDIA 610 drivers for current cards.
- **NVIDIA Legacy** — Standard plus NVIDIA 580 drivers for supported older
  cards.

## Trying Silen

Boot the ISO in a virtual machine or on supported hardware. The live
session runs entirely in memory, so changes are temporary until you
install.

- Log in to the live console as `silen` with password `silen`.
- The live root password is `2010`. Installed systems lock the root account,
  so use `doas` there.
- On desktop images, tty1 signs in automatically and starts the selected
  desktop. Use `Ctrl+Alt+F2` for a regular console.
- The text installer opens once per live session. The graphical installer
  remains available as **Install Silen** in the application menu.
- Wired networking uses DHCP through NetworkManager. For Wi-Fi, run
  `doas nmtui`, or connect with
  `doas nmcli --ask device wifi connect "NETWORK_NAME"`.

## Installing and managing software

SPK is the native package manager. On a running Silen system:

```bash
doas spk ls                  # list registered packages
doas spk get ./NAME.spk      # install a local package archive
```

Repository commands such as `spk sync`, `spk search` and `spk info` work
with configured, signed repository metadata. SPK protects required
packages, verifies package contents and signatures, and keeps locally
edited configuration files when removing software.

## Installing Silen

The text installer writes a GPT layout with a FAT32 EFI system partition,
optional swap and an ext4 root, then unpacks the live image onto the
target disk. The graphical installer remains available from the menu. The
desktop and graphics variant are fixed by the image you booted. After
installation, COSMIC uses the COSMIC greeter on VT 1. Niri and Hyprland
start from a normal tty1 login.

## Project status

Silen is under active development. Live images for all editions and
graphics variants build and boot in virtual machines. Physical GPU,
Wi-Fi and Secure Boot testing is still pending. See
[docs/silen.md](docs/silen.md) for the current scope,
[docs/architecture.md](docs/architecture.md) for how the system fits
together, and [docs/packages.md](docs/packages.md) for SPK.

## Documentation

- [Architecture](docs/architecture.md) — boot flow, base system and editions
- [Packages](docs/packages.md) — SPK and package management
- [Project overview and status](docs/silen.md)
- [Build guide](docs/build.md) — how to build images from source
- [Installer](installer/README.md) — what the installer does

## Repositories

- [SilenLinux](https://github.com/SilenLinux/SilenLinux) — system,
  bootstrap, kernel, ISO tools and configuration
- [SPK](https://github.com/SilenLinux/spk) — package manager and format
- [Packages](https://github.com/SilenLinux/packages) — source recipes
