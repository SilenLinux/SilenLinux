fetch https://github.com/libffi/libffi/releases/download/v3.8.3/libffi-3.8.3.tar.gz \
    ec4eced49619165c5a18a66b00a0a501250e74eb1b0e7b6547c8beabf95a98e2 sha256sum
fetch https://github.com/PCRE2Project/pcre2/releases/download/pcre2-10.49/pcre2-10.49.tar.gz \
    929f0b20e62879252a15886b06c89f1edef61a363cbd5826fb041080a5e557ae sha256sum
fetch https://zlib.net/fossils/zlib-1.3.1.tar.gz \
    9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23 sha256sum
fetch https://download.gnome.org/sources/glib/2.88/glib-2.88.4.tar.xz \
    25fd169f3b2f91fe2391ad297883ce0fcf30c69fc789ffd1c9672d1332b1c5a8 sha256sum
fetch https://github.com/jpirko/libndp/archive/refs/tags/v1.9.tar.gz \
    e564f5914a6b1b799c3afa64c258824a801c1b79a29e2fe6525b682249c65261 sha256sum
fetch https://github.com/thom311/libnl/releases/download/libnl3_12_0/libnl-3.12.0.tar.gz \
    fc51ca7196f1a3f5fdf6ffd3864b50f4f9c02333be28be4eeca057e103c0dd18 sha256sum
fetch https://ftp.gnu.org/gnu/nettle/nettle-3.10.2.tar.gz \
    fe9ff51cb1f2abb5e65a6b8c10a92da0ab5ab6eaf26e7fc2b675c45f1fb519b5 sha256sum
fetch https://ftp.gnu.org/gnu/libtasn1/libtasn1-4.21.0.tar.gz \
    1d8a444a223cc5464240777346e125de51d8e6abf0b8bac742ac84609167dc87 sha256sum
fetch https://www.gnupg.org/ftp/gcrypt/gnutls/v3.8/gnutls-3.8.14.tar.xz \
    7e2d258071f5db9620aa7ff34259331d004f7beafa3eb18560cfaf60acfbf02a sha256sum
fetch https://ftp.gnu.org/gnu/readline/readline-8.3.tar.gz \
    fe5383204467828cd495ee8d1d3c037a7eba1389c22bc6a041f627976f9061cc sha256sum
fetch https://www.jedsoft.org/releases/slang/slang-2.3.3.tar.bz2 \
    f9145054ae131973c61208ea82486d5dd10e3c5cdad23b7c4a0617743c8f5a18 sha256sum
fetch https://ftp.osuosl.org/pub/rpm/popt/releases/popt-1.x/popt-1.19.tar.gz \
    c25a4838fc8e4c1c8aacb8bd620edb3084a3d63bf8987fdad3ca2758c63240f9 sha256sum
fetch https://gitlab.com/newt-ui/newt/-/releases/0.52.25/downloads/newt-0.52.25.tar.gz \
    ef0ca9ee27850d1a5c863bb7ff9aa08096c9ed312ece9087b30f3a426828de82 sha256sum
fetch https://w1.fi/releases/wpa_supplicant-2.12.2.tar.gz \
    69355cba5418b1beefbb0ab1dee8516ad863b19abab942b22535b6cd113012c5 sha256sum
fetch https://cdn.kernel.org/pub/software/network/wireless-regdb/wireless-regdb-2026.09.03.tar.xz \
    b22e0901227b820cd1c280abe681a15b773a5103a5e10dc442e94ebb34cbf58d sha256sum
fetch https://gitlab.freedesktop.org/NetworkManager/NetworkManager/-/releases/1.58.1/downloads/NetworkManager-1.58.1.tar.xz \
    262864cfd198123d3e5dbe91937441b97ee9059d6d712e1a5bfbb1c54668d14d sha256sum

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$jobs" <<'BUILD'
set -euo pipefail
jobs="$1"
sysroot=/work/sysroot
target=x86_64-silen-linux-gnu
export PATH="/work/tools/bin:$PATH"
export CC="$target-gcc" AR="$target-ar" RANLIB="$target-ranlib" CFLAGS='-O2 -g0 -std=gnu17'
export PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig:$sysroot/usr/share/pkgconfig" PKG_CONFIG_SYSROOT_DIR="$sysroot"
scratch="$(mktemp -d /work/network-manager-build-XXXXXXXX)"
trap 'printf "NetworkManager build files: %s\n" "$scratch"' ERR
cd "$scratch"

autotools() (
    local archive="$1" marker="$2" tree="${3:-${1%.tar.*}}"
    shift 3
    [[ ! -e "$sysroot/$marker" ]] || return 0
    printf 'Building %s\n' "$tree"
    tar -xf "/work/sources/$archive"
    cd "$tree"
    if [[ ! -x configure ]]; then autoreconf -fi; fi
    ./configure --prefix=/usr --libdir=/usr/lib --disable-static \
        --build="$(gcc -dumpmachine)" --host="$target" "$@"
    make -j"$jobs"
    make DESTDIR="$sysroot" install
)

autotools libffi-3.8.3.tar.gz usr/lib/pkgconfig/libffi.pc '' --disable-docs
autotools pcre2-10.49.tar.gz usr/lib/pkgconfig/libpcre2-8.pc ''
if [[ ! -f "$sysroot/usr/lib/pkgconfig/zlib.pc" ]]; then
    tar -xf /work/sources/zlib-1.3.1.tar.gz
    (
        cd zlib-1.3.1
        ./configure --prefix=/usr
        make -j"$jobs" all
        make DESTDIR="$sysroot" install
    )
fi
if [[ ! -f "$sysroot/usr/lib/pkgconfig/glib-2.0.pc" ]]; then
    tar -xf /work/sources/glib-2.88.4.tar.xz
    meson setup glib glib-2.88.4 --cross-file=/work/silen.ini --wrap-mode=nodownload \
        --prefix=/usr --libdir=lib --buildtype=release -Dauto_features=disabled \
        -Dlibmount=enabled -Dtests=false
    ninja -C glib -j"$jobs"
    DESTDIR="$sysroot" meson install -C glib --no-rebuild
fi
autotools v1.9.tar.gz usr/lib/pkgconfig/libndp.pc libndp-1.9
autotools libnl-3.12.0.tar.gz usr/lib/pkgconfig/libnl-3.0.pc '' --disable-cli
autotools gmp-6.3.0.tar.bz2 usr/lib/libgmp.so.10 ''
autotools nettle-3.10.2.tar.gz usr/lib/pkgconfig/hogweed.pc '' --enable-shared --disable-documentation
autotools libtasn1-4.21.0.tar.gz usr/lib/pkgconfig/libtasn1.pc '' --disable-doc
autotools gnutls-3.8.14.tar.xz usr/lib/pkgconfig/gnutls.pc '' \
    --with-included-unistring --without-p11-kit --without-idn --without-tpm --without-tpm2 \
    --without-brotli --without-zstd --disable-cxx --disable-doc --disable-tools --disable-tests --disable-nls
if [[ ! -f "$sysroot/usr/lib/libreadline.so.8" ]]; then
    tar -xf /work/sources/readline-8.3.tar.gz
    (
        cd readline-8.3
        ./configure --prefix=/usr --libdir=/usr/lib --build="$(gcc -dumpmachine)" --host="$target" \
            --with-curses --disable-static
        make -j"$jobs" SHLIB_LIBS=-lncursesw
        make DESTDIR="$sysroot" SHLIB_LIBS=-lncursesw install
    )
fi
autotools popt-1.19.tar.gz usr/lib/pkgconfig/popt.pc '' --disable-nls
autotools slang-2.3.3.tar.bz2 usr/lib/pkgconfig/slang.pc '' --without-pcre --without-onig --without-png
if [[ ! -f "$sysroot/usr/lib/pkgconfig/libnewt.pc" ]]; then
    tar -xf /work/sources/newt-0.52.25.tar.gz
    (
        cd newt-0.52.25
        ./configure --prefix=/usr --libdir=/usr/lib --build="$(gcc -dumpmachine)" --host="$target" \
            --without-python --disable-nls
        make -j"$jobs"
        make instroot="$sysroot" install
    )
fi
wpa_source=/work/sources/wpa_supplicant-2.12.2.tar.gz
wpa_files=("$sysroot"/usr/bin/{wpa_supplicant,wpa_cli} "$sysroot/usr/share/dbus-1/system.d/wpa_supplicant.conf"
    "$sysroot/usr/share/dbus-1/system-services/fi.w1.wpa_supplicant1.service"
    "$sysroot/usr/lib/systemd/system/wpa_supplicant.service")
tar -xOf "$wpa_source" wpa_supplicant-2.12.2/wpa_supplicant/defconfig > wpa.config
printf 'CONFIG_TLS=openssl\n' >> wpa.config
for feature in DRIVER_NL80211 LIBNL32 CTRL_IFACE_DBUS_NEW CTRL_IFACE_DBUS_INTRO EAP_TLS SAE AP; do
    grep -Fxq "CONFIG_$feature=y" wpa.config ||
        { printf 'Missing wpa_supplicant feature %s\n' "$feature" >&2; exit 1; }
done
wpa_sums() {
    sha256sum "$wpa_source" wpa.config "${wpa_files[@]}"
}
if [[ ! -f /work/wpa.sha256 || "$(cat /work/wpa.sha256)" != "$(wpa_sums)" ]]; then
    tar -xf "$wpa_source"
    (
        cd wpa_supplicant-2.12.2/wpa_supplicant
        cp "$scratch/wpa.config" .config
        export EXTRA_CFLAGS="$(pkg-config --cflags dbus-1 libnl-3.0)"
        make -j"$jobs"
        install -Dm755 wpa_supplicant "$sysroot/usr/bin/wpa_supplicant"
        install -Dm755 wpa_cli "$sysroot/usr/bin/wpa_cli"
        install -Dm644 dbus/dbus-wpa_supplicant.conf "$sysroot/usr/share/dbus-1/system.d/wpa_supplicant.conf"
        sed 's|@BINDIR@|/usr/bin|g' dbus/fi.w1.wpa_supplicant1.service.in \
            > "$sysroot/usr/share/dbus-1/system-services/fi.w1.wpa_supplicant1.service"
        sed 's|@BINDIR@|/usr/bin|g' systemd/wpa_supplicant.service.in > "$sysroot/usr/lib/systemd/system/wpa_supplicant.service"
    )
    wpa_sums > wpa.sha256
    mv -T wpa.sha256 /work/wpa.sha256
fi
tar -xf /work/sources/wireless-regdb-2026.09.03.tar.xz
for file in regulatory.db regulatory.db.p7s; do
    install -Dm644 "wireless-regdb-2026.09.03/$file" "$sysroot/usr/lib/firmware/$file"
done
install -Dm644 wireless-regdb-2026.09.03/LICENSE "$sysroot/usr/share/licenses/wireless-regdb/LICENSE"

wifi_plugin="$sysroot/usr/lib/NetworkManager/1.58.1/libnm-device-plugin-wifi.so"
if [[ ! -f "$sysroot/.networkmanager" || ! -s "$wifi_plugin" ]]; then
    tar -xf /work/sources/NetworkManager-1.58.1.tar.xz
    meson setup nm NetworkManager-1.58.1 --cross-file=/work/silen.ini --wrap-mode=nodownload \
        --prefix=/usr --libdir=lib --sbindir=bin --libexecdir=libexec --sysconfdir=/etc --localstatedir=/var \
        --buildtype=release -Dcrypto=gnutls -Dlibpsl=false -Dlibaudit=no -Dselinux=false -Dpolkit=false \
        -Dconfig_auth_polkit_default=root-only -Dsession_tracking_consolekit=false -Dreadline=libreadline \
        -Dintrospection=false -Dvapi=false -Dqt=false -Dman=false -Dtests=no -Dmodem_manager=false \
        -Dppp=false -Dovs=false -Dnbft=false -Debpf=false -Dclat=false -Dnm_cloud_setup=false \
        -Dfirewalld_zone=false -Difupdown=false -Dconfig_dhcp_default=internal -Dwifi=true -Diwd=false \
        -Dsystemdsystemunitdir=/usr/lib/systemd/system -Dudev_dir=/usr/lib/udev
    ninja -C nm -j"$jobs"
    DESTDIR="$sysroot" meson install -C nm --no-rebuild
    touch "$sysroot/.networkmanager"
fi
loader=("$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$sysroot/usr/lib:$sysroot/usr/lib/systemd")
"${loader[@]}" --list "$wifi_plugin" >/dev/null
"${loader[@]}" "$sysroot/usr/bin/wpa_supplicant" -h | grep 'nl80211 ='
"${loader[@]}" --list "$sysroot/usr/bin/wpa_supplicant" | grep 'libdbus-1.so'
"${loader[@]}" "$sysroot/usr/bin/nmcli" --version
cd /work
rm -rf -- "$scratch"
BUILD
