# Silen installer

The installer is the Qt 6 Widgets application in `main.cpp`. CMake builds it
against Qt Widgets in the selected build image. The ISO build uses the same
image to stage the private runtime used by the installer and Silen Welcome.
The build cache keys include the image ID. Keep that image to reproduce the
same Qt inputs. The ISO ships package versions, corresponding source links,
license texts and replacement instructions in
`/usr/share/licenses/silen-qt6`.

```sh
cmake -S installer -B out/installer/ui
cmake --build out/installer/ui -j2
QT_QPA_PLATFORM=offscreen out/installer/ui/silen-installer
bash installer/test-extraction.sh
```

The live desktop opens Install Silen once per session. The application
launcher can reopen it. The installer runs the backend
`install-system` through sudo in a private mount namespace.

The backend writes GPT, a FAT32 EFI system partition and an ext4 root, then
extracts the verified SquashFS system from the live medium. It removes the
live user, live autologin and installer files from the installed system. The
new account uses password-based sudo through `silen-admin`.

The edition is fixed by the image. The Welcome page shows the detected
edition as information only; it cannot be changed. The install request has
no desktop field. The backend reads `/usr/share/silen/live-profile` from the
verified SquashFS and installs the desktop that belongs to that image.

After installation, COSMIC uses its greeter with greetd on VT 1, with a
getty on VT 2. Silen Welcome opens on the first COSMIC login. On Umbriel,
Niri and Hyprland, log in on tty1 to start the desktop.

The helper reads NUL-terminated fields from stdin in this order. Send the
disk path, disk sequence, `ERASE <disk path>`, username, hostname, keyboard
layout, keyboard variant, timezone, language, locale and password. The
desktop and graphics variant come only from the image metadata
(`/usr/share/silen/live-profile` and `/usr/share/silen/graphics-profile`).

Test installation only in a disposable virtual machine with a blank disk
and the ISO as optical media.
Never put the test password in arguments, logs or serial command history.
