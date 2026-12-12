fetch https://cdn.kernel.org/pub/software/utils/pciutils/pciutils-3.15.0.tar.xz \
    c02940f430841ecf158d5d9a50007afc4d5353c8678a2455003ca0b2c4e9f5ff sha256sum
fetch https://github.com/libusb/libusb/releases/download/v1.0.30/libusb-1.0.30.tar.bz2 \
    fea36f34f9156400209595e300840767ab1a385ede1dc7ee893015aea9c6dbaf sha256sum
fetch https://cdn.kernel.org/pub/linux/utils/usb/usbutils/usbutils-020.tar.xz \
    20287d68fcd9ebb50a05ba0645a4af7583bd8dfc7307215ba121e4bc6d057aa1 sha256sum

hardware_inputs="$( {
    sha256sum "$project/bootstrap/hardware.sh" "$work/silen.ini" "$work/tools/.gcc-source" \
        "$work/sysroot"/usr/lib/{libudev.so.1,libkmod.so.2,libc.so.6}
    podman image inspect --format '{{.Id}}' "$image"
} | sha256sum | cut -d' ' -f1)"
podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$jobs" "$hardware_inputs" <<'BUILD'
set -euo pipefail
jobs="$1"
sysroot=/work/sysroot
target=x86_64-silen-linux-gnu
export PATH="/work/tools/bin:$PATH"
export PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig:$sysroot/usr/share/pkgconfig" PKG_CONFIG_SYSROOT_DIR="$sysroot"
files=("$sysroot"/usr/{bin/lspci,bin/lsusb,share/hwdata/pci.ids,lib/libusb-1.0.so.0})
if [[ -f hardware.sha256 && "$(head -1 hardware.sha256)" == "$2" ]] &&
    [[ "$(tail -n +2 hardware.sha256)" == "$(sha256sum "${files[@]}")" ]]; then
    printf 'Using verified PCI and USB tools\n'
    exit
fi
scratch="$(mktemp -d /work/hardware-build-XXXXXXXX)"
trap 'printf "Hardware tool build files: %s\n" "$scratch"' ERR
cd "$scratch"
tar -xf /work/sources/pciutils-3.15.0.tar.xz
make -C pciutils-3.15.0 -j"$jobs" CROSS_COMPILE="$target-" HOST=x86_64-linux PREFIX=/usr \
    IDSDIR=/usr/share/hwdata ZLIB=no DNS=no HWDB=no LIBKMOD=yes lspci
tar -xf /work/sources/libusb-1.0.30.tar.bz2
(
    cd libusb-1.0.30
    ./configure --prefix=/usr --libdir=/usr/lib --disable-static --host="$target" --build="$(gcc -dumpmachine)"
    make -j"$jobs"
    make DESTDIR="$sysroot" install
)
tar -xf /work/sources/usbutils-020.tar.xz
meson setup usb usbutils-020 --cross-file=/work/silen.ini --wrap-mode=nodownload --buildtype=release
ninja -C usb -j"$jobs" lsusb
install -Dm644 pciutils-3.15.0/pci.ids "$sysroot/usr/share/hwdata/pci.ids"
install -m755 pciutils-3.15.0/lspci usb/lsusb "$sysroot/usr/bin/"
{ printf '%s\n' "$2"; sha256sum "${files[@]}"; } > hardware.sha256
mv -T hardware.sha256 /work/hardware.sha256
cd /work
rm -rf -- "$scratch"
BUILD
