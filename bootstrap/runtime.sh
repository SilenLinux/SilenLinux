fetch https://www.kernel.org/pub/linux/utils/util-linux/v2.42/util-linux-2.42.4.tar.xz \
    fbd62a100ab7bb8746ba0661255c3c48185b1e9021507c624da01fbc696330ec sha256sum
fetch https://codeload.github.com/systemd/systemd/tar.gz/refs/tags/v262.2 \
    116432ee9dce9bfef4c7da7963c6de41899ab44197f2876ee99545707a5c7c1f sha256sum

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$jobs" <<'BUILD'
set -euo pipefail
jobs="$1"
target=x86_64-silen-linux-gnu
sysroot=/work/sysroot
export PATH="/work/tools/bin:$PATH"
export PKG_CONFIG_SYSROOT_DIR="$sysroot"
export PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig:$sysroot/usr/share/pkgconfig"

scratch="$(mktemp -d /work/runtime-build-XXXXXXXX)"
trap 'printf "Runtime build files: %s\n" "$scratch"' ERR
if [[ ! -x "$sysroot/usr/bin/mount" ]]; then
    tar -xf /work/sources/util-linux-2.42.4.tar.xz -C "$scratch"
    (
        cd "$scratch/util-linux-2.42.4"
        CC="$target-gcc" CFLAGS='-O2 -g0' ./configure \
            --prefix=/usr --bindir=/usr/bin --sbindir=/usr/bin --libdir=/usr/lib \
            --host="$target" --build="$(./config.guess)" \
            --disable-all-programs --enable-libmount --enable-libblkid --enable-libsmartcols \
            --enable-mount --enable-agetty --enable-switch_root --enable-usrdir-path \
            --without-pam --without-selinux --without-systemd --without-udev --without-python \
            --disable-nls --disable-makeinstall-chown --disable-makeinstall-setuid
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache \
    --library-path "$sysroot/usr/lib" "$sysroot/usr/bin/mount" --version

if [[ ! -x "$sysroot/usr/lib/systemd/systemd" ]]; then
    command -v gperf >/dev/null || { printf 'Rebuild the development image with gperf\n' >&2; exit 1; }
    python3 -c 'import jinja2'
    tar -xf /work/sources/v262.2 -C "$scratch"
    cat > "$scratch/silen.ini" <<'MESON'
[binaries]
c = '/work/tools/bin/x86_64-silen-linux-gnu-gcc'
ar = '/work/tools/bin/x86_64-silen-linux-gnu-ar'
strip = '/work/tools/bin/x86_64-silen-linux-gnu-strip'
pkg-config = '/usr/bin/pkg-config'

[host_machine]
system = 'linux'
cpu_family = 'x86_64'
cpu = 'x86_64'
endian = 'little'

[properties]
sys_root = '/work/sysroot'
pkg_config_libdir = ['/work/sysroot/usr/lib/pkgconfig', '/work/sysroot/usr/share/pkgconfig']
needs_exe_wrapper = true

[built-in options]
c_args = ['-O2', '-g0']
MESON
    meson setup "$scratch/build" "$scratch/systemd-262.2" --cross-file="$scratch/silen.ini" \
        --prefix=/usr --libdir=lib --sbindir=bin --sysconfdir=/etc --localstatedir=/var \
        -Dmode=release -Dvcs-tag=false -Dauto_features=disabled -Dtranslations=false -Dtests=false \
        -Dman=disabled -Dhtml=disabled -Defi=false -Dtpm=false -Ddefault-dns-over-tls=no \
        -Ddns-over-tls=false -Dnetworkd=true -Dresolve=true -Dlogind=false -Dlibmount=enabled \
        -Dblkid=enabled -Dinstall-sysconfdir=true -Dhwdb=false -Dfirstboot=false
    ninja -C "$scratch/build" -j"$jobs"
    DESTDIR="$sysroot" meson install -C "$scratch/build" --no-rebuild
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache \
    --library-path "$sysroot/usr/lib/systemd:$sysroot/usr/lib" "$sysroot/usr/lib/systemd/systemd" --version
rm -rf -- "$scratch"
BUILD

printf 'Cross-built util-linux and systemd staged in %s/sysroot\n' "$work"
[[ "$stage" != cross-systemd ]] || return 0

fetch https://github.com/besser82/libxcrypt/releases/download/v4.5.2/libxcrypt-4.5.2.tar.xz \
    71513a31c01a428bccd5367a32fd95f115d6dac50fb5b60c779d5c7942aec071 sha256sum
fetch https://github.com/shadow-maint/shadow/releases/download/4.20.4/shadow-4.20.4.tar.xz \
    639d03cd7821b4086deba50485a1b8041acbb0d1d3c33c20ebd4708e0eeb9bc7 sha256sum

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$jobs" <<'BUILD'
set -euo pipefail
jobs="$1"
target=x86_64-silen-linux-gnu
sysroot=/work/sysroot
export PATH="/work/tools/bin:$PATH"
export CC="$target-gcc" CFLAGS='-O2 -g0 -std=gnu17'
export PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" PKG_CONFIG_SYSROOT_DIR="$sysroot"
scratch="$(mktemp -d /work/auth-build-XXXXXXXX)"
trap 'printf "Authentication build files: %s\n" "$scratch"' ERR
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
if [[ ! -x "$sysroot/usr/bin/login" ]]; then
    tar -xf /work/sources/shadow-4.20.4.tar.xz -C "$scratch"
    (
        cd "$scratch/shadow-4.20.4"
        ./configure --prefix=/usr --bindir=/usr/bin --sbindir=/usr/bin --sysconfdir=/etc \
            --host="$target" --build="$(build-aux/config.guess)" --disable-nls \
            --without-libpam --without-audit --without-selinux --without-libbsd \
            --without-attr --without-acl --disable-man --disable-logind
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$sysroot/usr/lib" \
    --list "$sysroot/usr/bin/login" | grep 'libcrypt.so.1'
rm -rf -- "$scratch"
BUILD

root="$out/rootfs"
[[ "$(realpath -m -- "$root")" == "$root" ]] || die "unsafe root filesystem path"
runtime="$(mktemp -d "$work/rootfs-XXXXXXXX")"
trap 'printf "Root assembly files: %s\n" "$runtime"' ERR
install -d "$runtime/root/"{boot,dev,etc/spk,home,proc,root,run,sys,tmp,usr/bin,usr/lib,var/cache,var/lib}
chmod 1777 "$runtime/root/tmp"
for dir in bin lib share; do
    cp -a -- "$work/sysroot/usr/$dir" "$runtime/root/usr/"
done
cp -a -- "$work/sysroot/etc/." "$runtime/root/etc/"
install -m755 "$out/work/spk" "$runtime/root/usr/bin/spk"
install -m644 "$project/config/os-release" "$runtime/root/usr/lib/os-release"
ln -sfn ../usr/lib/os-release "$runtime/root/etc/os-release"
ln -sfn ../lib/systemd/systemd "$runtime/root/usr/bin/init"
for spec in bin:usr/bin sbin:usr/bin lib:usr/lib lib64:usr/lib usr/sbin:bin usr/lib64:lib; do
    ln -sfn "${spec#*:}" "$runtime/root/${spec%%:*}"
done
printf 'silen-independent1\n' > "$runtime/root/etc/spk/root"
printf 'root:x:0:0:root:/root:/usr/bin/bash\nsilen:x:1000:1000:Silen:/home/silen:/usr/bin/bash\n' > "$runtime/root/etc/passwd"
printf 'root:x:0:\ntty:x:5:\nsilen:x:1000:\n' > "$runtime/root/etc/group"
printf 'root:!:0:0:99999:7:::\nsilen:!:0:0:99999:7:::\n' > "$runtime/root/etc/shadow"
chmod 0600 "$runtime/root/etc/shadow"
install -d "$runtime/root/etc/tmpfiles.d"
printf '%s\n' 'd /home/silen 0755 silen silen -' > "$runtime/root/etc/tmpfiles.d/silen-home.conf"
printf 'passwd: files\ngroup: files\nshadow: files\nhosts: files dns\n' > "$runtime/root/etc/nsswitch.conf"
mkdir -p "$runtime/root/etc/systemd/network" "$runtime/root/etc/systemd/system/multi-user.target.wants"
cat > "$runtime/root/etc/systemd/network/20-wired.network" <<'NETWORK'
[Match]
Type=ether

[Network]
DHCP=yes
NETWORK
for service in systemd-networkd systemd-resolved; do
    ln -s "../../../../usr/lib/systemd/system/$service.service" \
        "$runtime/root/etc/systemd/system/multi-user.target.wants/$service.service"
done
ln -sfn ../run/systemd/resolve/stub-resolv.conf "$runtime/root/etc/resolv.conf"
if [[ -d "$root" ]]; then
    mv -T -- "$root" "$runtime/previous"
fi
if ! mv -T -- "$runtime/root" "$root"; then
    if [[ -d "$runtime/previous" ]]; then mv -T -- "$runtime/previous" "$root"; fi
    die "could not replace the generated root filesystem"
fi
rm -rf -- "$runtime"
printf 'Independent runtime staged at %s\n' "$root"
