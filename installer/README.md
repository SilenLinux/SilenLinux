# Silen installer

The primary installer is a Bash and whiptail text interface. It runs in
kitty or COSMIC Terminal and starts automatically once per live session.
It copies the running live system onto a disk, then offers reboot, power
off or an exit to the live shell.

The graphical Qt 6 installer remains included. Open **Install Silen** from
the application menu to use it.

## What it does

The text installer shows the detected desktop, then asks for language,
regional format, keyboard layout and variant, timezone, hostname,
username and password. It lists disks with their size, model and existing
partitions. You choose no swap or a 2, 4 or 8 GiB swap partition. Before
anything is written it shows a summary and requires typing `ERASE /dev/...`
for the selected disk. Cancelling a dialog offers the live shell.

The graphical installer covers the same disk, locale, keyboard and user
settings without the swap option.

The edition and graphics variant cannot be changed in either installer.
They are fixed by the ISO you booted: the installers read
`/usr/share/silen/live-profile` and `/usr/share/silen/graphics-profile`
from the verified live system and install exactly that desktop and driver
set.

## What it writes to disk

The backend creates a GPT partition table with:

- a 1 GiB FAT32 EFI System Partition,
- an optional swap partition, and
- an ext4 root filesystem using the remaining space.

It then extracts the verified SquashFS system from the live medium onto
the new root. Live-session-only pieces — the live user, automatic live
login and the installer itself — are removed from the installed system.
The new user manages the system through password-based `doas` via the
`silen-admin` group. `sudo` remains a small compatibility command.

After installation:

- **COSMIC** starts the COSMIC greeter with greetd on VT 1 and keeps a
  getty on VT 2. Silen Welcome opens on the first COSMIC login.
- **Niri and Hyprland** start from a normal tty1 login.

## How it is organized

- `silen-tui-installer` is the primary Bash and whiptail interface.
  `silen-tui-installer-run` starts it in kitty or COSMIC Terminal.
- `main.cpp` and the other C++ files build the optional Qt 6 interface.
- The backend helper `install-system` runs under `doas` in a private
  mount namespace. It reads NUL-terminated request fields from stdin:
  disk path, disk sequence, `ERASE <disk path>`, username, hostname,
  keyboard layout, keyboard variant, timezone, language, locale, password,
  desktop configuration and swap size. The desktop configuration must
  match the image metadata.
- **Silen Welcome** is the first-login welcome application.

The ISO ships the Qt package versions used by the installer, along with
their corresponding source links, license texts and replacement
instructions under `/usr/share/licenses/silen-qt6`.

## Safety notes

- Installation erases the selected disk. Use a disposable virtual machine
  with a blank disk for testing installs.
- Never pass the test password on command lines, in logs or in shell
  history.
