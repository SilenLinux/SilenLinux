# Silen Linux

**Reliable by default. Powerful when you want it.**

<p align="center">
  <img src="docs/screenshots/beyond-light/instantwm-desktop.png" alt="The Beyond Light live desktop with the Silen wallpaper and InstantWM top bar" width="900">
</p>

[Download First Light](https://github.com/SilenLinux/SilenLinux/releases/tag/v1.0) ·
[Official website](https://silenlinux.org) ·
[Beyond Light desktop screenshots](docs/screenshots/beyond-light/README.md)

Silen Linux is a lightweight Fedora-based Linux distribution for x86_64 UEFI
systems. The live ISO opens the native Qt installer in an InstantWM Wayland
session with Nocturne Launcher, Foot, Thunar, and Firefox.

The live session is temporary. Changes made while running from the ISO last
until shutdown. A UEFI system with Secure Boot disabled is required. Installed
systems use Silen `/etc/os-release` and `/usr/lib/os-release` branding, support
English, German and French locales, and use systemd-resolved with public DNS
fallbacks.

## Beyond Light preview

The screenshots show a test build of Silen Linux 1.5 Beyond Light. The 1.5
installer offers InstantWM, COSMIC, and Sway, detects graphics hardware, and
shows compatible driver choices. New installations include Silen Welcome
and Make, GCC, G++, CMake, and Ninja. First Light remains the public download.

## At a glance

| Component | Details |
| --- | --- |
| Base | Fedora Linux 45, x86_64 |
| Desktop | InstantWM on the live ISO. Beyond Light offers InstantWM, COSMIC, and Sway when installing |
| Login | SDDM for InstantWM and Sway. COSMIC Greeter for COSMIC |
| Boot | UEFI and GRUB |
| Packages | RPM and DNF5 |
| Live account | `silen` / `silen`, with `sudo` access |
| Installer | Silen Qt installer using Fedora 45 package repositories |
| Persistence | None; live changes are discarded at shutdown |

The installer checks whether the Fedora repository is reachable over Wi-Fi or
Ethernet. Installation erases the entire disk named in the final confirmation,
including existing operating systems and their partitions.

## Basic InstantWM navigation

InstantWM uses tags instead of a conventional workspace switcher. Tags appear in
the top bar, and each window can belong to one or more tags.

| Action | Shortcut |
| --- | --- |
| Open Nocturne Launcher | `Super+Space` or `Super+D` |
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

The installer opens on Welcome. Use **Network Setup** if you need to connect.
The Beyond Light installer lets you review your choices offline and requires a
working connection to start installation.

See [building](docs/building.md), [architecture](docs/architecture.md), and
[package selection](docs/packages.md).
