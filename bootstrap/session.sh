build_pam() {
    fetch https://github.com/besser82/libxcrypt/releases/download/v4.5.2/libxcrypt-4.5.2.tar.xz \
        71513a31c01a428bccd5367a32fd95f115d6dac50fb5b60c779d5c7942aec071 sha256sum
    fetch https://github.com/linux-pam/linux-pam/releases/download/v1.7.4/Linux-PAM-1.7.4.tar.xz \
        c343f85891c6fbdd039599612a63144a4c6ebc1b74cad7cfd1e49315d67c0ab2 sha256sum

    podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
        "$image" bash -s -- "$jobs" <<'BUILD'
set -euo pipefail
jobs="$1"
sysroot=/work/sysroot
target=x86_64-silen-linux-gnu
export PATH="/work/tools/bin:$PATH"
export CC="$target-gcc" CFLAGS='-O2 -g0 -std=gnu17'
export PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" PKG_CONFIG_SYSROOT_DIR="$sysroot"
scratch="$(mktemp -d /work/session-build-XXXXXXXX)"
trap 'printf "PAM build files: %s\n" "$scratch"' ERR
if [[ ! -f "$sysroot/usr/lib/libcrypt.so.1" ]]; then
    tar -xf /work/sources/libxcrypt-4.5.2.tar.xz -C "$scratch"
    (
        cd "$scratch/libxcrypt-4.5.2"
        ./configure --prefix=/usr --libdir=/usr/lib --host="$target" \
            --build="$(build-aux/config.guess)" --disable-static --disable-werror
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
if [[ ! -f "$sysroot/usr/lib/security/pam_unix.so" ]]; then
    tar -xf /work/sources/Linux-PAM-1.7.4.tar.xz -C "$scratch"
    meson setup "$scratch/pam" "$scratch/Linux-PAM-1.7.4" --cross-file=/work/silen.ini \
        --prefix=/usr --libdir=lib --sbindir=bin --sysconfdir=/etc --localstatedir=/var \
        -Dauto_features=disabled -Dgetlogin=enabled -Dexamples=false -Dpam_unix=enabled \
        -Dvendordir=/usr/lib/pam.d
    ninja -C "$scratch/pam" -j"$jobs"
    DESTDIR="$sysroot" meson install -C "$scratch/pam" --no-rebuild
fi
rm -rf -- "$scratch"
BUILD
}

build_dbus() {
    fetch https://github.com/libexpat/libexpat/releases/download/R_2_11_0/expat-2.11.0.tar.xz \
        61e7614b602201c28a189dafee78f5bceaee192bbde46a930752ff09cf5542fa sha256sum
    fetch https://dbus.freedesktop.org/releases/dbus/dbus-1.16.6.tar.xz \
        b22886548ec21a2a8347b47f32f0b97ec911c4cac86c421dc1e9ac52ed4d354a sha256sum

    podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
        "$image" bash -s -- "$jobs" <<'BUILD'
set -euo pipefail
jobs="$1"
sysroot=/work/sysroot
target=x86_64-silen-linux-gnu
export PATH="/work/tools/bin:$PATH"
export CC="$target-gcc" CFLAGS='-O2 -g0'
export PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig:$sysroot/usr/share/pkgconfig" PKG_CONFIG_SYSROOT_DIR="$sysroot"
scratch="$(mktemp -d /work/session-build-XXXXXXXX)"
trap 'printf "D-Bus build files: %s\n" "$scratch"' ERR
if [[ ! -e "$sysroot/usr/lib/pkgconfig/expat.pc" ]]; then
    tar -xf /work/sources/expat-2.11.0.tar.xz -C "$scratch"
    (
        cd "$scratch/expat-2.11.0"
        ./configure --prefix=/usr --libdir=/usr/lib --host="$target" \
            --build="$(conftools/config.guess)" --without-docbook --without-xmlwf --disable-static
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
if [[ ! -x "$sysroot/usr/bin/dbus-daemon" ]]; then
    tar -xf /work/sources/dbus-1.16.6.tar.xz -C "$scratch"
    meson setup "$scratch/dbus" "$scratch/dbus-1.16.6" --cross-file=/work/silen.ini \
        --prefix=/usr --libdir=lib --libexecdir=libexec --sysconfdir=/etc --localstatedir=/var \
        -Dauto_features=disabled -Dsystemd=enabled -Druntime_dir=/run \
        -Dsystemd_system_unitdir=/usr/lib/systemd/system -Dsystemd_user_unitdir=/usr/lib/systemd/user
    ninja -C "$scratch/dbus" -j"$jobs"
    DESTDIR="$sysroot" meson install -C "$scratch/dbus" --no-rebuild
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$sysroot/usr/lib:$sysroot/usr/lib/systemd" \
    "$sysroot/usr/bin/dbus-daemon" --version
rm -rf -- "$scratch"
BUILD
}
