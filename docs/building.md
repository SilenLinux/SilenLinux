# Build and validate

On Fedora 45 x86_64, run the entry point as a regular user with sudo access. A first build needs access to Fedora mirrors, the instantOS helper release archives and the sources pinned by the Nocturne Cargo lockfile. The ISO builder verifies the SHA-256 checksum of the prebuilt InstantWM RPM in `packages/prebuilt/` and uses it for both the live desktop and the installer payload.

```bash
./builder/build.sh
```

Host packages used by the compose include dnf5, fedora-repos, fedora-gpg-keys, rpm-build, redhat-rpm-config, curl, bubblewrap, util-linux, erofs-utils, grub2-tools-extra, grub2-efi-x64-modules, mtools, xorriso, gcc-c++, CMake, qt6-qtdeclarative-devel, qt6-qtbase-devel, ninja-build, cargo, rust and gtk3-devel. Validation uses qemu-system-x86, edk2-ovmf, qemu-ui-egl-headless, qemu-device-display-virtio-gpu-gl, python3-pexpect and python3-pillow. The host needs sufficient free space for the downloaded RPMs, the unpacked root, and the completed ISO.

The builder verifies its inputs and runs the RPM build as the invoking user. DNF installs the Fedora packages with signature checking inside an offline bubblewrap namespace. Its only writable host mount is the newly allocated compose directory. The namespace receives a synthetic /dev, private /proc, and an empty /sys. It has no host EFI variables, physical block devices or systemd sockets. The image-building phase uses regular files for the live root, FAT boot image and ISO. Namespace mounts expire when the process exits. Cleanup checks the specific work mount for nested mounts.

Fedora's Lorax/livemedia-creator supports Kickstart-driven Anaconda installs into an image. Silen instead uses DNF5 installroot and Fedora's dracut-live format to compose its live tree directly. This keeps the build free of virtual machines, Anaconda installations, loop mounts and partitioning. [Lorax](https://weldr.io/lorax/livemedia-creator.html) · [DNF5 installroot](https://dnf5.readthedocs.io/en/latest/misc/installroot.7.html)

Each successful compose is published in a timestamped directory under `builder/output`. From that directory, verify the image and run the test.

```bash
sha256sum -c SHA256SUMS
systemd-run --user --scope -p MemoryMax=7G -p MemoryHigh=6G -p MemorySwapMax=0 \
  timeout -k 20s 75m ../../../scripts/test-uefi.py --install Silen-Linux-1.0-x86_64.iso
```

The harness starts one 4 GiB, two-vCPU VM and logs actual cgroup memory use every five seconds. Omit `--install` for the live-desktop test, or use `--diagnostics` for serial boot diagnostics. The test starts OVMF with a disposable variable store, a read-only CD, a virtual NIC, and virtio GL graphics backed by a host render node. The optional `--install` test adds a fresh 22 GiB qcow2 under its own evidence directory. A virtual firmware credential enables a serial login for the test. The script signs in using the public live account, inspects the graphical session and sends virtual keyboard events to exercise its shortcuts. The diagnostics test selects the second GRUB entry and captures kernel and initramfs messages with Plymouth disabled. Both tests check for a guest-initiated poweroff. Evidence is saved under `builder/output/uefi-*/`.

## Update the inputs

After editing `builder/config/packages.conf`, resolve it against the official release metadata and review the resulting lock before rebuilding. The Python bindings for libdnf5 are required for this maintenance step. A successful resolution writes SHA256 sums obtained directly from the repository metadata.

```bash
mkdir -p builder/cache/metadata
python3 builder/lock-fedora.py > builder/config/fedora45.sha256.new && mv builder/config/fedora45.sha256.new builder/config/fedora45.sha256
```

Regenerate the installed-system lock separately with `python3 builder/lock-fedora.py --installed > builder/config/target.sha256`.

For an instantOS helper update, compare its release notes, source tag and CLI flags. Update the RPM spec and the checksums from the upstream GitHub release metadata. The build verifies cached files on every run.

To update InstantWM, refresh the tracked source snapshot and its RPM spec, including the release and source revision. Install the spec's `BuildRequires` and run the standalone package build.

```bash
CARGO_BUILD_JOBS=2 ./builder/package-desktop.sh --rebuild-instantwm
```

Verify the rebuilt binary RPM in `builder/cache/rpmbuild/RPMS/x86_64/`. Replace the previous InstantWM RPM in `packages/prebuilt/` and regenerate `instantwm.sha256` in that directory with `sha256sum`. Commit the updated source, spec, RPM and checksum together.
