fetch https://www.kernel.org/pub/linux/utils/util-linux/v2.42/util-linux-2.42.4.tar.xz \
    fbd62a100ab7bb8746ba0661255c3c48185b1e9021507c624da01fbc696330ec sha256sum
fetch https://www.kernel.org/pub/linux/utils/kernel/kmod/kmod-34.2.tar.xz \
    5a5d5073070cc7e0c7a7a3c6ec2a0e1780850c8b47b3e3892226b93ffcb9cb54 sha256sum
fetch https://download.savannah.gnu.org/releases/attr/attr-2.5.2.tar.xz \
    f2e97b0ab7ce293681ab701915766190d607a1dba7fae8a718138150b700a70b sha256sum
fetch https://download.savannah.gnu.org/releases/acl/acl-2.3.2.tar.xz \
    97203a72cae99ab89a067fe2210c1cbf052bc492b479eca7d226d9830883b0bd sha256sum
fetch https://codeload.github.com/systemd/systemd/tar.gz/refs/tags/v262.2 \
    116432ee9dce9bfef4c7da7963c6de41899ab44197f2876ee99545707a5c7c1f sha256sum

fetch https://ftp.gnu.org/gnu/findutils/findutils-4.10.0.tar.xz \
    1387e0b67ff247d2abde998f90dfbf70c1491391a59ddfecb8ae698789f0a4f5 sha256sum
fetch https://ftp.gnu.org/gnu/grep/grep-3.12.tar.xz \
    2649b27c0e90e632eadcd757be06c6e9a4f48d941de51e7c0f83ff76408a07b9 sha256sum
fetch https://ftp.gnu.org/gnu/sed/sed-4.10.tar.xz \
    b8e72182b2ec96a3574e2998c47b7aaa64cc20ce000d8e9ac313cc07cecf28c7 sha256sum
fetch https://ftp.gnu.org/gnu/gawk/gawk-5.4.1.tar.xz \
    07f6f7342b7febe4313fc2c2542ad93d64fe20ad8717200109f105a826f5fd37 sha256sum
fetch https://ftp.gnu.org/gnu/cpio/cpio-2.15.tar.bz2 \
    937610b97c329a1ec9268553fb780037bcfff0dcffe9725ebc4fd9c1aa9075db sha256sum
fetch https://ftp.gnu.org/gnu/gzip/gzip-1.15.tar.xz \
    9aa0cc780dec156b8282844833b342ab7cb08c25d2cd9a1869cdd0df31deff48 sha256sum
fetch https://sourceware.org/ftp/lvm2/LVM2.2.03.31.tgz \
    254131e28b22d55531d211886afbfdc219e77a4df802e3ec9b66d889ff22bf6d0a6c2df9c5ff017592d92e1dce0f658a6628fb321c1e90152ff7257492218242
fetch https://codeload.github.com/dracut-ng/dracut/tar.gz/refs/tags/113 \
    a476ed20c8675ab6fd760a8210b2393afca0321d411747f3976f54fbb4b436b3 sha256sum

cat > "$work/silen.ini.tmp" <<'MESON'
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
mv -T -- "$work/silen.ini.tmp" "$work/silen.ini"

. "$project/bootstrap/session.sh"
build_pam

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
if [[ ! -x "$sysroot/usr/bin/getopt" ]]; then
    tar -xf /work/sources/util-linux-2.42.4.tar.xz -C "$scratch"
    (
        cd "$scratch/util-linux-2.42.4"
        CC="$target-gcc" CFLAGS='-O2 -g0' ./configure \
            --prefix=/usr --bindir=/usr/bin --sbindir=/usr/bin --libdir=/usr/lib \
            --host="$target" --build="$(./config.guess)" \
            --enable-usrdir-path --disable-asciidoc --disable-libpam \
            --disable-login --disable-chfn-chsh --disable-su --disable-runuser \
            --without-selinux --without-systemd --without-udev --without-python \
            --disable-nls --disable-makeinstall-chown --disable-makeinstall-setuid
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache \
    --library-path "$sysroot/usr/lib" "$sysroot/usr/bin/mount" --version

if [[ ! -x "$sysroot/usr/bin/depmod" ]]; then
    tar -xf /work/sources/kmod-34.2.tar.xz -C "$scratch"
    meson setup "$scratch/kmod" "$scratch/kmod-34.2" --cross-file=/work/silen.ini \
        --prefix=/usr --libdir=lib --sbindir=bin --buildtype=release \
        -Dzstd=disabled -Dxz=disabled -Dzlib=disabled -Dopenssl=disabled \
        -Dmanpages=false -Dbashcompletiondir=no -Dfishcompletiondir=no -Dzshcompletiondir=no
    ninja -C "$scratch/kmod" -j"$jobs"
    DESTDIR="$sysroot" meson install -C "$scratch/kmod" --no-rebuild
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache \
    --library-path "$sysroot/usr/lib" "$sysroot/usr/bin/kmod" --version

if [[ ! -f "$sysroot/.attr-source" ]]; then
    tar -xf /work/sources/attr-2.5.2.tar.xz -C "$scratch"
    (
        cd "$scratch/attr-2.5.2"
        CC="$target-gcc" CFLAGS='-O2 -g0' ./configure --prefix=/usr --libdir=/usr/lib \
            --host="$target" --build="$(./build-aux/config.guess)" --disable-nls
        make -j"$jobs"
        make DESTDIR=/work/attr install
        install -Dm644 doc/COPYING.LGPL /work/attr/usr/share/licenses/libattr/COPYING.LGPL
        install -Dm644 doc/COPYING /work/attr/usr/share/licenses/libattr/COPYING
        cp -a /work/attr/usr/. "$sysroot/usr/"
    )
    touch "$sysroot/.attr-source"
fi

if [[ ! -f "$sysroot/.acl-source" ]]; then
    tar -xf /work/sources/acl-2.3.2.tar.xz -C "$scratch"
    (
        cd "$scratch/acl-2.3.2"
        CC="$target-gcc" CFLAGS='-O2 -g0' ./configure --prefix=/usr --libdir=/usr/lib \
            --host="$target" --build="$(./build-aux/config.guess)" --disable-nls
        make -j"$jobs"
        make DESTDIR=/work/acl install
        install -Dm644 doc/COPYING.LGPL /work/acl/usr/share/licenses/libacl/COPYING.LGPL
        install -Dm644 doc/COPYING /work/acl/usr/share/licenses/libacl/COPYING
        cp -a /work/acl/usr/. "$sysroot/usr/"
    )
    touch "$sysroot/.acl-source"
fi

if [[ ! -f "$sysroot/.systemd-with-acl" ]]; then
    command -v gperf >/dev/null || { printf 'Rebuild the development image with gperf\n' >&2; exit 1; }
    python3 -c 'import jinja2'
    tar -xf /work/sources/v262.2 -C "$scratch"
    meson setup "$scratch/build" "$scratch/systemd-262.2" --cross-file=/work/silen.ini \
        --prefix=/usr --libdir=lib --sbindir=bin --sysconfdir=/etc --localstatedir=/var \
        -Dmode=release -Dvcs-tag=false -Dauto_features=disabled -Dtranslations=false -Dtests=false \
        -Dman=disabled -Dhtml=disabled -Defi=false -Dtpm=false -Ddefault-dns-over-tls=no \
        -Ddns-over-tls=false -Dnetworkd=true -Dresolve=true -Dlogind=true -Dpam=enabled -Dlibmount=enabled \
        -Dblkid=enabled -Dkmod=enabled -Dacl=enabled -Dinstall-sysconfdir=true -Dhwdb=false -Dfirstboot=false
    ninja -C "$scratch/build" -j"$jobs"
    DESTDIR=/work/systemd-acl meson install -C "$scratch/build" --no-rebuild
    cp -a /work/systemd-acl/. "$sysroot/"
    touch "$sysroot/.systemd-with-logind" "$sysroot/.systemd-with-acl"
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache \
    --library-path "$sysroot/usr/lib/systemd:$sysroot/usr/lib" "$sysroot/usr/lib/systemd/systemd" --version
for source in findutils-4.10.0.tar.xz grep-3.12.tar.xz sed-4.10.tar.xz gawk-5.4.1.tar.xz cpio-2.15.tar.bz2 gzip-1.15.tar.xz; do
    directory="${source%.tar.*}"
    program="${directory%-*}"
    [[ "$program" != findutils ]] || program=find
    [[ -x "$sysroot/usr/bin/$program" ]] && continue
    tar -xf "/work/sources/$source" -C "$scratch"
    (
        cd "$scratch/$directory"
        CC="$target-gcc" CFLAGS='-O2 -g0 -std=gnu17' ./configure \
            --prefix=/usr --host="$target" --disable-nls
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
done

if [[ ! -x "$sysroot/usr/bin/dmsetup" ]]; then
    tar -xf /work/sources/LVM2.2.03.31.tgz -C "$scratch"
    (
        cd "$scratch/LVM2.2.03.31"
        CC="$target-gcc" CFLAGS='-O2 -g0 -std=gnu17' ./configure \
            --prefix=/usr --bindir=/usr/bin --sbindir=/usr/bin --libdir=/usr/lib --sysconfdir=/etc \
            --host="$target" --disable-selinux --disable-readline --disable-nls \
            --disable-udev_sync --disable-udev_rules --disable-dmeventd
        make -j"$jobs" device-mapper
        make DESTDIR="$sysroot" install_device-mapper
    )
fi

if [[ ! -x "$sysroot/usr/bin/dracut" ]]; then
    tar -xf /work/sources/113 -C "$scratch"
    (
        cd "$scratch/dracut-113"
        export CC="$target-gcc" CFLAGS='-O2 -g0 -std=gnu17'
        ./configure --prefix=/usr --sysconfdir=/etc --sbindir=/usr/bin \
            --disable-documentation --disable-dracut-cpio
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
rm -rf -- "$scratch"
BUILD

printf 'Cross-built util-linux and systemd staged in %s/sysroot\n' "$work"
[[ "$stage" != cross-systemd ]] || return 0

build_dbus

fetch https://github.com/shadow-maint/shadow/releases/download/4.20.4/shadow-4.20.4.tar.xz \
    639d03cd7821b4086deba50485a1b8041acbb0d1d3c33c20ebd4708e0eeb9bc7 sha256sum
fetch https://github.com/Duncaen/OpenDoas/releases/download/v6.8.2/opendoas-6.8.2.tar.gz \
    28dca29adec5f4336465812d9e2243f599e62a78903de71c24f0cd6fe667edac sha256sum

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
if [[ ! -f "$sysroot/.shadow-with-pam" ]]; then
    tar -xf /work/sources/shadow-4.20.4.tar.xz -C "$scratch"
    (
        cd "$scratch/shadow-4.20.4"
        ./configure --prefix=/usr --bindir=/usr/bin --sbindir=/usr/bin --sysconfdir=/etc \
            --host="$target" --build="$(build-aux/config.guess)" --disable-nls \
            --with-libpam --without-audit --without-selinux --without-libbsd \
            --without-attr --without-acl --disable-man
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
    touch "$sysroot/.shadow-with-pam"
fi
if [[ ! -x "$sysroot/usr/bin/doas" ]]; then
    tar -xf /work/sources/opendoas-6.8.2.tar.gz -C "$scratch"
    (
        cd "$scratch/opendoas-6.8.2"
        sed -i 's/if (rule->cmd) {$/if (1) {/' doas.c
        CC="$target-gcc" CFLAGS='-O2 -g0' ./configure --prefix=/usr --sysconfdir=/etc \
            --pamdir=/etc/pam.d --with-pam --with-timestamp
        sed -i 's/^[[:space:]]*chown /: /' GNUmakefile
        make -j"$jobs" CC="$target-gcc"
        make DESTDIR="$sysroot" install
    )
fi
chmod 4755 "$sysroot/usr/bin/doas"
rm -rf -- "$sysroot/usr/libexec/sudo" "$sysroot/usr/share/doc/sudo" "$sysroot/etc/sudoers.d" \
    "$sysroot/var/lib/sudo" "$sysroot/run/sudo"
rm -f -- "$sysroot/usr/bin/"{sudoedit,sudoreplay,visudo,cvtsudoers} \
    "$sysroot/etc/"{sudoers,sudoers.dist,sudo.conf} "$sysroot/usr/include/sudo_plugin.h" \
    "$sysroot/usr/share/man/man1/cvtsudoers.1" \
    "$sysroot/usr/share/man/man5/"{sudo,sudoers,sudo_plugin,sudoers_timestamp,sudo.conf}.5 \
    "$sysroot/usr/share/man/man8/"{sudo,sudoedit,sudoreplay,visudo,sudo_sendlog}.8
rm -f -- "$sysroot/etc/doas.conf"
cat > "$sysroot/etc/doas.conf" <<'EOF'
permit persist :silen-admin
permit nopass root
EOF
chmod 0440 "$sysroot/etc/doas.conf"
install -d "$sysroot/etc/pam.d" "$sysroot/usr/lib/tmpfiles.d"
cat > "$sysroot/etc/pam.d/doas" <<'EOF'
auth required pam_unix.so
account required pam_unix.so
password required pam_unix.so
session required pam_unix.so
EOF
printf '%s\n' 'z /usr/bin/doas 4755 root root -' > "$sysroot/usr/lib/tmpfiles.d/doas.conf"
cat > "$sysroot/usr/bin/sudo" <<'EOF'
#!/bin/sh
set -eu
noninteractive=0
user=
while [ $# -gt 0 ]; do
    case "$1" in
        -n) noninteractive=1; shift ;;
        -u)
            [ $# -ge 2 ] || { printf 'sudo: -u needs a user\n' >&2; exit 1; }
            user=$2
            shift 2
            ;;
        -u*) user=${1#-u}; shift ;;
        -i|-s|-H|-E) shift ;;
        --) shift; break ;;
        -*) printf 'sudo: unsupported option %s\n' "$1" >&2; exit 1 ;;
        *) break ;;
    esac
done
[ $# -gt 0 ] || { printf 'sudo: a command is required\n' >&2; exit 1; }
if [ -n "$user" ]; then set -- -u "$user" "$@"; fi
if [ "$noninteractive" -eq 1 ]; then set -- -n "$@"; fi
exec /usr/bin/doas "$@"
EOF
chmod 755 "$sysroot/usr/bin/sudo"
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$sysroot/usr/lib" \
    --list "$sysroot/usr/bin/login" | grep 'libpam.so.0'
rm -rf -- "$scratch"
BUILD

. "$project/bootstrap/terminal.sh"
. "$project/bootstrap/network.sh"
. "$project/bootstrap/network-manager.sh"
. "$project/bootstrap/hardware.sh"

glibc_version="${glibc#glibc-}"
printf '%s\n' "${glibc_version%.tar.xz}" > "$work/glibc-version.tmp"
mv -T -- "$work/glibc-version.tmp" "$work/glibc-version"

root="$out/rootfs"
[[ "$(realpath -m -- "$root")" == "$root" ]] || die "unsafe root filesystem path"
runtime="$(mktemp -d "$work/rootfs-XXXXXXXX")"
trap 'printf "Root assembly files: %s\n" "$runtime"' ERR
install -d "$runtime/root/"{boot,dev,etc/spk,home,proc,root,run,sys,tmp,usr/bin,usr/lib,var/cache,var/lib,var/tmp}
chmod 1777 "$runtime/root/"{tmp,var/tmp}
install -d "$runtime/root/etc/sysctl.d"
printf "%s\n" "net.ipv4.ping_group_range = 0 2147483647" > "$runtime/root/etc/sysctl.d/50-ping.conf"
for dir in bin lib libexec share; do
    [[ -d "$work/sysroot/usr/$dir" ]] || continue
    cp -a -- "$work/sysroot/usr/$dir" "$runtime/root/usr/"
done
cp -a -- "$work/sysroot/usr/sbin/." "$runtime/root/usr/bin/"
cp -a -- "$work/sysroot/etc/." "$runtime/root/etc/"
install -Dm644 "$project/config/bash/profile" "$runtime/root/etc/profile"
install -Dm644 "$project/config/bash/bash.bashrc" "$runtime/root/etc/bash.bashrc"
install -Dm644 "$project/config/bash/bashrc" "$runtime/root/etc/skel/.bashrc"
install -m644 "$project/config/bash/bashrc" "$runtime/root/root/.bashrc"
install -d "$runtime/db/usr/lib/udev/hwdb.d"
tar -xf "$work/sources/v262.2" --strip-components=2 -C "$runtime/db/usr/lib/udev/hwdb.d" \
    systemd-262.2/hwdb.d/20-{usb,pci}-{vendor-model,classes}.hwdb
systemd-hwdb --root="$runtime/db" --usr --strict update
install -m644 "$runtime/db/usr/lib/udev/hwdb.bin" "$runtime/root/usr/lib/udev/"
install -m755 "$out/work/spk" "$runtime/root/usr/bin/spk"
install -m644 "$project/config/os-release" "$runtime/root/usr/lib/os-release"
ln -sfn ../usr/lib/os-release "$runtime/root/etc/os-release"
ln -sfn ../lib/systemd/systemd "$runtime/root/usr/bin/init"
for spec in bin:usr/bin sbin:usr/bin lib:usr/lib lib64:usr/lib usr/sbin:bin usr/lib64:lib; do
    ln -sfn "${spec#*:}" "$runtime/root/${spec%%:*}"
done
printf 'silen-independent1\n' > "$runtime/root/etc/spk/root"
chmod 0644 "$runtime/root/etc/spk/root"
printf 'root:x:0:0:root:/root:/usr/bin/bash\nsilen:x:1000:1000:Silen:/home/silen:/usr/bin/bash\n' > "$runtime/root/etc/passwd"
printf 'root:x:0:\ntty:x:5:\nsilen:x:1000:\n' > "$runtime/root/etc/group"
printf 'root:!:0:0:99999:7:::\nsilen:!:0:0:99999:7:::\n' > "$runtime/root/etc/shadow"
chmod 0600 "$runtime/root/etc/shadow"
install -d "$runtime/root/etc/tmpfiles.d"
printf '%s\n' 'd /home/silen 0755 silen silen -' > "$runtime/root/etc/tmpfiles.d/silen-home.conf"
install -d "$runtime/root/etc/pam.d"
cat > "$runtime/root/etc/pam.d/login" <<'PAM'
auth required pam_unix.so
account required pam_unix.so
password required pam_unix.so
session required pam_unix.so
session required pam_systemd.so
PAM
printf 'passwd: files\ngroup: files\nshadow: files\nhosts: files dns\n' > "$runtime/root/etc/nsswitch.conf"
mkdir -p "$runtime/root/etc/NetworkManager" "$runtime/root/etc/systemd/system-preset" \
    "$runtime/root/etc/systemd/system/multi-user.target.wants"
cat > "$runtime/root/etc/NetworkManager/NetworkManager.conf" <<'NETWORK'
[main]
dhcp=internal
dns=systemd-resolved

[device]
wifi.backend=wpa_supplicant
NETWORK
cat > "$runtime/root/etc/systemd/system-preset/10-silen.preset" <<'PRESET'
enable NetworkManager.service
disable systemd-networkd*
PRESET
for service in NetworkManager systemd-resolved; do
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
