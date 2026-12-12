# Silen installer preview

Build the interface with Qt 6 Widgets and CMake.

```sh
cmake -S installer -B out/installer/ui
cmake --build out/installer/ui -j2
QT_QPA_PLATFORM=offscreen out/installer/ui/silen-installer --preview
bash installer/test-extraction.sh
```

The interface uses the original welcome artwork and Silen logo. Packaging
the interface requires Qt 6 Widgets and its platform plugins built for
independent Silen. A host build is useful for previewing the interface.

Build a separate experimental Standard image with the offline backend.

```sh
SILEN_INSTALLER=1 JOBS=4 bash iso/build.sh standard
```

The image adds partitioning tools and carries the filesystem digest and
GRUB tools on the ISO. The helper requires a private mount namespace, a
read-only live boot medium, and typed confirmation of the selected disk.
Test installation only in a disposable virtual machine. The backend
currently configures an authenticated tty1 login that starts COSMIC on
the active seat. Integration with the COSMIC graphical greeter is pending.
