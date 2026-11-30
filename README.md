# Silen Linux

**Reliable by default. Powerful when you want it.**

<p align="center">
  <img src="docs/images/silen-desktop.png" alt="The Silen Linux live desktop running InstantWM on Wayland" width="900">
</p>

Silen Linux is a lightweight x86_64 UEFI live system built from Fedora Linux 45
RPMs. It boots into native InstantWM Wayland through SDDM and opens the Silen
installer automatically. The desktop stays deliberately small: a tiling window
manager, a terminal, a browser, a file manager, and the normal Fedora tooling
underneath.

The live session is temporary. Changes made while running from the ISO last
until shutdown. A UEFI system with Secure Boot disabled is required.

## At a glance

| Component | Details |
| --- | --- |
| Base | Fedora Linux 45, x86_64 |
| Desktop | InstantWM 0.9.0, native Wayland with XWayland |
| Login | SDDM with live autologin |
| Boot | UEFI, GRUB, and the Silen Plymouth splash |
| Init and services | systemd, NetworkManager, systemd-resolved, PipeWire |
| Packages | RPM and DNF5 |
| Live account | `silen` / `silen`, with `sudo` access |
| Installer | Silen Qt installer using Fedora 45 package repositories |
| Persistence | None; live changes are discarded at shutdown |

The live image checks the Fedora 45 repository asynchronously, supports both
Wi-Fi and Ethernet, and walks through localization, account creation, and disk
selection. Validation builds keep physical writes disabled until the disposable
VM installation path has been fully validated.

## Basic InstantWM navigation

InstantWM uses tags instead of a conventional workspace switcher. Tags appear in
the top bar, and each window can belong to one or more tags.

| Action | Shortcut |
| --- | --- |
| Open the application launcher | `Super+D` |
| Open a terminal | `Super+Return` |
| Open the file manager | `Super+E` |
| Open Firefox | `Super+B` |
| Switch to tag 1 through 9 | `Super+1` ... `Super+9` |
| Show every tag | `Super+0` |
| Move the focused window to a tag | `Super+Shift+1` ... `Super+Shift+9` |
| Return to the previous tag view | `Super+Tab` |
| Focus the previous window | `Super+Shift+Tab` |
| Focus a window by direction | `Super+Arrow` |
| Move a window by direction | `Super+Shift+Arrow` |
| Resize a window by direction | `Super+Control+Arrow` |
| Toggle the focused window between tiling and floating | `Super+Shift+Space` |
| Close the focused window | `Super+Q` |

With no window focused, `Super+Q` opens the power menu. The top bar also shows
the active tags, layout state, clock, and InstantWM version. The default
bindings live in `desktop/instantwm/config.toml`; the installed system copies
that file to `~/.config/instantwm/config.toml`.

## First steps in the live session

| Task | Command or shortcut |
| --- | --- |
| Connect to Wi-Fi | `nmtui`, or the installer's Network Setup button |
| Check the connection | `ping google.com` or `curl -I https://fedoraproject.org` |
| Show system information | `fastfetch` |
| Install or query packages | `dnf`, `dnf5` |
| Restart the installer | Close it and run `silen-installer` |
| Open another terminal | `Super+Return` |

The installer starts on Welcome. Connect to the network first, then continue
through localization, the user account, the destination disk, and the summary.
The Internet page rechecks connectivity automatically and with its Refresh
button. Ethernet connections are detected without any setup.

## Release

The previous X11 milestone, the
[first Fedora-based live release](https://github.com/SilenLinux/SilenLinux/releases/tag/fedora-45-live-20261130),
includes the bootable ISO and its SHA256 checksum. It requires x86_64 UEFI with
Secure Boot off. The current Wayland and installer tree is built from source
using the instructions below.

## Build

```bash
./builder/build.sh
```

Each successful compose publishes an ISO, SHA256SUMS, a package manifest, and an
initramfs inventory together under `builder/output/`. The host must run Fedora
45 x86_64 and have the documented build dependencies installed.

See [building](docs/building.md), [architecture](docs/architecture.md), and
[package selection](docs/packages.md). Installer development and lightweight
preview instructions are in [installer/README.md](installer/README.md).
