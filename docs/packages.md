# Silen Linux Package Selection

## Overview

The Silen Linux live ISO includes a minimal, sensible set of packages beyond
the Void Linux `base-system` package (which is included by default by
void-mklive).

## Package List

Packages are defined in `builder/config/packages.conf`.

### Networking

| Package | Purpose |
|---------|---------|
| `dhcpcd` | DHCP client for automatic IPv4 configuration |
| `wpa_supplicant` | Wi-Fi WPA/WPA2 supplicant |
| `iw` | Wireless configuration utility |
| `openssh` | SSH server and client |
| `curl` | Data transfer tool |

### Filesystem Utilities

| Package | Purpose |
|---------|---------|
| `e2fsprogs` | ext2/ext3/ext4 filesystem utilities |
| `dosfstools` | FAT filesystem utilities (mkfs.fat, fsck.fat) |
| `gptfdisk` | GPT partition table tools (gdisk, sgdisk, cgdisk) |

### Text Editors

| Package | Purpose |
|---------|---------|
| `vim` | Vi IMproved text editor |
| `nano` | Simple, user-friendly text editor |
| `less` | Terminal pager |

### Hardware and System Information

| Package | Purpose |
|---------|---------|
| `lm_sensors` | Hardware monitoring (temperature, fans, voltages) |
| `dmidecode` | DMI table decoder (system information) |
| `pciutils` | PCI bus utilities (`lspci`, `setpci`) |
| `usbutils` | USB bus utilities (`lsusb`) |
| `htop` | Interactive process viewer |
| `smartmontools` | Disk health monitoring (`smartctl`) |

### Firmware

| Package | Purpose |
|---------|---------|
| `linux-firmware` | Firmware binaries for various hardware devices |
| `intel-ucode` | Intel CPU microcode updates |
| `amd-ucode` | AMD CPU microcode updates |

### Time Synchronization

| Package | Purpose |
|---------|---------|
| `chrony` | NTP client and server |

### Package Manager

| Package | Purpose |
|---------|---------|
| `xbps` | Void Linux binary package manager |

## Adding or Removing Packages

Edit `builder/config/packages.conf` and modify the `PACKAGES` array. Then
rebuild:

```bash
sudo ./builder/build.sh
```

All package names must be valid Void Linux binary package names available in
the default Void repositories.
