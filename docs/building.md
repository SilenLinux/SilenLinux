# Building the Silen Linux ISO

## Prerequisites

The build must be run on **Void Linux** as **root**. void-mklive relies on
XBPS and chroot operations that require root privileges.

### Required packages

On Void Linux, install these packages before building:

```bash
xbps-install -Su xbps mksquashfs-tools xorriso syslinux grub \
    efi-efivarfs dosfstools
```

Additional build dependencies may be needed depending on your host system.
See void-mklive's README for the complete dependency list.

### Dependency check

The build script (`builder/build.sh`) performs a dependency check before
starting and will abort if any required tool is missing.

## Build Command

From the project root directory:

```bash
# Run as root
sudo ./builder/build.sh
```

The script supports running from any working directory -- it resolves all
paths relative to its own location.

### Passing additional mklive options

Additional options after `--` are passed directly to void-mklive's
`mklive.sh`:

```bash
sudo ./builder/build.sh -- -v linux-lts
```

## Output Location

The generated ISO is placed in:

```
builder/output/silen-live-x86_64-0.1.0-<YYYYMMDD>.iso
```

## Changing the Package Selection

Edit `builder/config/packages.conf` and add or remove package names from the
`PACKAGES` array. All package names must be valid Void Linux binary package
names.

Example:

```bash
PACKAGES=(
    dhcpcd
    wpa_supplicant
    vim
    # add more packages here
)
```

Then rebuild:

```bash
sudo ./builder/build.sh
```

## How void-mklive Integration Works

`builder/build.sh` is a thin wrapper around `void-mklive/mklive.sh`:

1. Sources configuration from `builder/config/` (ISO metadata, packages,
   services).
2. Checks that required build tools are available.
3. Changes to the `builder/void-mklive/` directory (required because
   `mklive.sh` uses relative paths for `data/`, `isolinux/`, `grub/`,
   `keys/`, and `dracut/`).
4. Exports `SPLASH_IMAGE` pointing to `live/branding/splash.png` for
   custom bootloader branding.
5. Invokes `mklive.sh` with:
   - `-a` architecture
   - `-T` boot title ("Silen Linux")
   - `-k` keymap
   - `-l` locale
   - `-i` initramfs compression
   - `-s` squashfs compression
   - `-p` package list
   - `-S` service list
   - `-I` include directory (`system/config/`) for system configuration
   - `-o` output file path

No upstream void-mklive files are modified.

## Known Limitations

- The build must run on Void Linux as root. It cannot run on other
  distributions or as a non-root user.
- The build requires network access to download packages from Void
  repositories.
- The ISO is minimal -- it does not include a desktop environment.
- The `installer/` directory is intentionally empty; no graphical or
  text-mode installer is included in this foundation.
- UEFI boot is supported; BIOS boot is available via isolinux as a
  secondary bootloader.
