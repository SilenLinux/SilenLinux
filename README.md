# Silen Linux

Reliable by default. Powerful when you want it.

Silen Linux is a lightweight x86_64 UEFI live system built from Fedora Linux 45 RPMs. It starts native InstantWM Wayland through SDDM and opens the Qt installer. Changes made in the live session last until shutdown.

The previous X11 milestone, the [first Fedora-based live release](https://github.com/SilenLinux/SilenLinux/releases/tag/fedora-45-live-20261130) includes the bootable ISO and its SHA256 checksum. It requires x86_64 UEFI with Secure Boot off.

| Action | Shortcut or command |
| --- | --- |
| Find and launch an application | Super+D |
| Open a terminal | Super+Return |
| Browse files | Super+E |
| Open Firefox | Super+B |
| Configure Wi-Fi | `nmtui` |
| Show system information | `fastfetch` |

The public live account and password are both `silen`. The account can run `sudo`. DNF manages packages.

## Build

```bash
./builder/build.sh
```

Each successful compose publishes an ISO, SHA256SUMS, a package manifest, and an initramfs inventory together under `builder/output/`. See [building](docs/building.md), [architecture](docs/architecture.md), and [package selection](docs/packages.md).
