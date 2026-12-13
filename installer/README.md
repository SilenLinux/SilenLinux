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
QT_QPA_PLATFORM=offscreen out/installer/ui/silen-installer --preview
bash installer/test-extraction.sh
```

Every normal image includes the installer and the "Install Silen Linux"
launcher. It opens on the live desktop and runs the offline backend
`install-system` through sudo in a private mount namespace.

The backend writes GPT, a FAT32 EFI system partition and an ext4 root, then
extracts the verified SquashFS system from the live medium. It removes the
live user, live autologin and installer files from the installed system. The
new account uses password-based sudo through `silen-admin`.

The live image boots COSMIC directly. Installed systems use the COSMIC
greeter with greetd on VT 1, with a getty fallback on VT 2. Silen Welcome
opens on the first graphical login only.

The helper receives a NUL-delimited request on stdin in this order: disk
path, disk sequence, literal `ERASE` followed by the disk path, username,
hostname, layout, timezone and password. Test installation only in a
disposable virtual machine with a blank disk and the ISO as optical media.
Never put the test password in arguments, logs or serial command history.
