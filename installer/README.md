# Silen installer

**Install Silen** is the graphical installer included on every Silen live
image. It is a Qt 6 Widgets application that guides you through setting up
the running live system onto a disk, then reboots into the installed
system.

## What it does

The installer walks through:

- **Welcome** — explains the installation and shows the edition and
  graphics variant detected from the live image.
- **Disk selection** — lets you choose the target disk and confirms the
  device and proposed changes before anything is written.
- **System settings** — language, locale, timezone, keyboard layout and
  variant.
- **User account** — username, hostname and password.

The edition and graphics variant cannot be changed in the installer. They
are fixed by the ISO you booted: the installer reads
`/usr/share/silen/live-profile` and `/usr/share/silen/graphics-profile`
from the verified live system and installs exactly that desktop and
driver set.

## What it writes to disk

The backend creates a GPT partition table with:

- a FAT32 EFI System Partition, and
- an ext4 root filesystem.

It then extracts the verified SquashFS system from the live medium onto
the new root. Live-session-only pieces — the live user, automatic live
login and the installer itself — are removed from the installed system.
The new user manages the system through password-based `sudo` via the
`silen-admin` group.

After installation:

- **COSMIC** starts the COSMIC greeter with greetd on VT 1 and keeps a
  getty on VT 2. Silen Welcome opens on the first COSMIC login.
- **Umbriel, Niri and Hyprland** start from a normal tty1 login.

## How it is organized

- `main.cpp` — the Qt 6 Widgets interface and its pages.
- The backend helper `install-system` runs under `sudo` in a private
  mount namespace. It reads NUL-terminated request fields from stdin:
  disk path, disk sequence, `ERASE <disk path>`, username, hostname,
  keyboard layout, keyboard variant, timezone, language, locale and
  password. No desktop or driver choice is passed; those come only from
  the image metadata.
- **Silen Welcome** is the first-login welcome application. The live
  session also opens the installer automatically once per session, and
  it can be reopened from the application launcher.

The ISO ships the Qt package versions used by the installer, along with
their corresponding source links, license texts and replacement
instructions under `/usr/share/licenses/silen-qt6`.

## Safety notes

- Installation erases the selected disk. Use a disposable virtual machine
  with a blank disk for testing installs.
- Never pass the test password on command lines, in logs or in shell
  history.
