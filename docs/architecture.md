# Silen Linux Architecture

## Project Identity

- **Project:** Silen Linux
- **Motto:** "Reliable by default. Powerful when you want it."
- **Base distribution:** Void Linux
- **Architecture:** x86_64
- **Init system:** runit
- **Package manager:** XBPS
- **ISO builder:** void-mklive
- **Boot mode:** UEFI (BIOS via isolinux also supported)

## Build Architecture

```
builder/
  build.sh              # Main build entry point
  config/
    iso.conf            # ISO metadata (title, version, arch, locale, etc.)
    packages.conf       # Package selection list
    services.conf       # runit services to enable
  void-mklive/          # Upstream void-mklive (unmodified)
  output/               # Generated ISO output directory
```

The build system wraps `void-mklive/mklive.sh` rather than reimplementing it.
Configuration is centralized in `builder/config/`, and build logic lives in
`builder/build.sh`.

## System Configuration

System configuration files live in `system/config/etc/` and are injected into
the live rootfs via void-mklive's `-I` (include directory) option:

| File | Purpose |
|------|---------|
| `etc/hostname` | System hostname (`silen`) |
| `etc/default/libc-locales` | Enabled locales (`en_US.UTF-8`) |
| `etc/timezone` | System timezone (`UTC`) |
| `etc/resolv.conf` | DNS resolver configuration |
| `etc/issue` | Pre-login banner |
| `etc/motd` | Post-login message of the day |

## Live Branding

Branding assets live in `live/branding/`:

| File | Purpose |
|------|---------|
| `splash.png` | Bootloader splash image (640x480) |
| `issue` | Live system issue banner |
| `motd` | Live system message of the day |

Additional branding assets live in `branding/`:

| File | Purpose |
|------|---------|
| `fastfetch.txt` | ASCII logo for fastfetch/system info |
| `logo/silen.txt` | Text-based Silen logo |

## Services

The following runit services are enabled in the live environment:

| Service | Purpose |
|---------|---------|
| `dhcpcd` | DHCP client for automatic network configuration |
| `sshd` | SSH server for remote access |
| `chronyd` | NTP time synchronization |

## Out of Scope

The following are intentionally NOT implemented in this foundation:

- Graphical installer, Qt installer, C++ installer backend
- Installation scripts, disk partitioning, user creation during installation
- Post-installation scripts, automatic installation to hard drive
- Cres package manager or any custom package manager
- Custom kernel, custom init system, custom bootloader
- Additional unrelated development scripts

The `installer/` directory remains untouched.
