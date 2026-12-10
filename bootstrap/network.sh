fetch https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz \
    809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03 sha256sum
fetch https://curl.se/download/curl-8.24.0.tar.xz \
    fc2186817a3966cc99567da5d7284bcd5ed0538d654a634f666ebeeeebe4b174 sha256sum
fetch https://curl.se/ca/cacert-2026-12-03.pem \
    e356a5219f234da64b8589947e3a6f1ed9fc0906358c8d354d804bf3c0ff2f12 sha256sum
fetch https://www.kernel.org/pub/linux/utils/net/iproute2/iproute2-7.3.0.tar.xz \
    5c1789d290bba048a6135ed1ab81b0402dd0fb528d1f1421765c42b1fc3d6289 sha256sum
fetch https://github.com/iputils/iputils/releases/download/20250605/iputils-20250605.tar.gz \
    475c643e5f55b302286267b97d3ce0f47ca3489ced8aa0401b1eeb1e68228d6b sha256sum

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$jobs" <<'BUILD'
set -euo pipefail
jobs="$1"
sysroot=/work/sysroot
target=x86_64-silen-linux-gnu
export PATH="/work/tools/bin:$PATH"
export PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" PKG_CONFIG_SYSROOT_DIR="$sysroot"
scratch="$(mktemp -d /work/network-build-XXXXXXXX)"
trap 'printf "Networking build files: %s\n" "$scratch"' ERR

if [[ ! -x "$sysroot/usr/bin/openssl" ]]; then
    tar -xf /work/sources/openssl-3.5.10.tar.gz -C "$scratch"
    (
        cd "$scratch/openssl-3.5.10"
        perl Configure linux-x86_64 --cross-compile-prefix="$target-" \
            --prefix=/usr --openssldir=/etc/ssl --libdir=lib no-tests
        make -j"$jobs" build_sw
        make DESTDIR="$sysroot" install_sw
    )
fi
if [[ ! -x "$sysroot/usr/bin/curl" ]]; then
    tar -xf /work/sources/curl-8.24.0.tar.xz -C "$scratch"
    (
        cd "$scratch/curl-8.24.0"
        CC="$target-gcc" ./configure --prefix=/usr --host="$target" --build="$(./config.guess)" \
            --with-openssl --with-ca-bundle=/etc/ssl/certs/ca-certificates.crt \
            --without-libpsl --without-zstd --without-brotli --without-nghttp2 \
            --without-zlib --without-libidn2 --disable-ldap --disable-ldaps
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
install -Dm644 /work/sources/cacert-2026-12-03.pem "$sysroot/etc/ssl/certs/ca-certificates.crt"

if [[ ! -x "$sysroot/usr/bin/ip" ]]; then
    tar -xf /work/sources/iproute2-7.3.0.tar.xz -C "$scratch"
    (
        cd "$scratch/iproute2-7.3.0"
        CC="$target-gcc" ./configure --libbpf_force off
        make -j"$jobs" CC="$target-gcc" AR="$target-ar" HAVE_ELF=n
        make DESTDIR="$sysroot" SBINDIR=/usr/bin install CC="$target-gcc" AR="$target-ar" HAVE_ELF=n
    )
fi
if [[ ! -x "$sysroot/usr/bin/ping" ]]; then
    tar -xf /work/sources/iputils-20250605.tar.gz -C "$scratch"
    cat > "$scratch/target.ini" <<MESON
[binaries]
c = '$target-gcc'
ar = '$target-ar'
strip = '$target-strip'
pkg-config = 'pkg-config'

[host_machine]
system = 'linux'
cpu_family = 'x86_64'
cpu = 'x86_64'
endian = 'little'
MESON
    meson setup "$scratch/iputils" "$scratch/iputils-20250605" \
        --cross-file "$scratch/target.ini" --prefix=/usr --buildtype=release \
        -DUSE_CAP=false -DUSE_IDN=false -DUSE_GETTEXT=false \
        -DBUILD_ARPING=false -DBUILD_CLOCKDIFF=false -DBUILD_MANS=false -DSKIP_TESTS=true
    DESTDIR="$sysroot" meson install -C "$scratch/iputils"
fi

for tool in 'openssl version' 'curl --version' 'ip -Version' 'ping -V'; do
    "$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$sysroot/usr/lib" \
        "$sysroot/usr/bin/"${tool% *} ${tool##* }
done
rm -rf -- "$scratch"
BUILD
