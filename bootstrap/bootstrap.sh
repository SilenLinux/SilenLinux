#!/usr/bin/env bash
set -euo pipefail
umask 022

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
work="$out/work/bootstrap"
image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
jobs="${JOBS:-$(nproc)}"
stage="${1:-all}"

die() { printf 'bootstrap: %s\n' "$*" >&2; exit 1; }

(($# <= 1)) || die "usage: bootstrap.sh [cross-binutils | cross-gcc | cross-glibc | cross-userland | cross-systemd | cross-cxx]"
case "$stage" in
    all|cross-binutils|cross-gcc|cross-glibc|cross-userland|cross-systemd|cross-cxx) ;;
    *) die "unknown stage $stage" ;;
esac
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || die "JOBS must be a positive integer"
for dir in "$work" "$work/sources" "$out/logs"; do
    [[ "$(realpath -m -- "$dir")" == "$dir" ]] || die "unsafe directory $dir"
    mkdir -p -- "$dir"
done
exec 9>"$work/lock"
flock 9
log="$(mktemp "$out/logs/bootstrap-XXXXXXXX")"; mv -- "$log" "$log.log"; log="$log.log"
printf 'Bootstrap log: %s\n' "$log"
exec > >(tee -a "$log") 2>&1

fetch() {
    local url="$1" digest="$2" source="$work/sources/${1##*/}" verifier="${3:-sha512sum}"
    if [[ ! -f "$source" ]]; then
        curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 -o "$source.part" "$url"
        mv -T -- "$source.part" "$source"
    fi
    printf '%s  %s\n' "$digest" "$source" | "$verifier" -c -
}

if [[ ! -f "$work/tools/.binutils-source" || ( "$stage" != cross-binutils && ! -f "$work/tools/.gcc-source" ) ]]; then
    "$project/bootstrap/environment.sh" resources 12
fi
archive=binutils-2.47.tar.xz
sha512=3126a1064374d8da40d4d70630c204ed1e75d542c447d53fca9778c7ceff095c28e9b445e15a313fef9729082d7966471ee6b5b715d479aa6d568528743e1d98
fetch "https://sourceware.org/pub/binutils/releases/$archive" "$sha512"
[[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] || die "rootless Podman is required"

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$archive" "$jobs" "$sha512" <<'BUILD'
set -euo pipefail
archive="$1"
jobs="$2"
digest="$3"
target=x86_64-silen-linux-gnu
test_tools() {
    local tools="$1" temp
    temp="$(mktemp -d /work/binutils-test-XXXXXXXX)"
    printf '.globl _start\n_start:\n mov $60, %%eax\n xor %%edi, %%edi\n syscall\n' |
        "$tools/bin/$target-as" -o "$temp/test.o"
    "$tools/bin/$target-ld" -o "$temp/test" "$temp/test.o"
    "$tools/bin/$target-readelf" -h "$temp/test" | grep 'Advanced Micro Devices X86-64'
    "$temp/test"
    rm -rf -- "$temp"
}
if [[ -f tools/.binutils-source && "$(<tools/.binutils-source)" == "$digest" ]]; then
    test_tools /work/tools
    printf 'Using cross Binutils\n'
    exit
fi
[[ ! -e tools && ! -L tools ]] || { printf 'Existing toolchain has a different source pin\n' >&2; exit 1; }
printf 'Building cross Binutils\n'
scratch="$(mktemp -d /work/binutils-build-XXXXXXXX)"
trap 'printf "Binutils build files: %s\n" "$scratch"' ERR
tar -xf "sources/$archive" -C "$scratch"
mkdir "$scratch/build"
cd "$scratch/build"
"../${archive%.tar.xz}/configure" --prefix=/work/tools --with-sysroot=/work/sysroot \
    --target="$target" --disable-nls --disable-werror --disable-gprofng --disable-gdb \
    --disable-gprof --without-zstd --without-debuginfod --disable-sframe     CFLAGS='-O2 -g0' CXXFLAGS='-O2 -g0'
make -j"$jobs" all
make DESTDIR="$scratch/install" install
test_tools "$scratch/install/work/tools"
printf '%s\n' "$digest" > "$scratch/install/work/tools/.binutils-source"
mv -T -- "$scratch/install/work/tools" /work/tools
cd /work
rm -rf -- "$scratch"
BUILD

printf 'Cross Binutils available in %s/tools\n' "$work"
[[ "$stage" != cross-binutils ]] || exit 0

gcc_sha=c51c30ca7422d0cbecf504b2e0f33c3aca31e0f90a76b65217f465163fa6fa17b3f5de39e145c47e5bab90ac0ce7fff3b03c8d553ae36e01faaea5a50f8648d1
fetch https://gcc.gnu.org/pub/gcc/releases/gcc-16.2.0/gcc-16.2.0.tar.xz "$gcc_sha"
fetch https://gcc.gnu.org/pub/gcc/infrastructure/gmp-6.3.0.tar.bz2 \
    3b684c9bcb9ede2b7e54d0ba4c9764bfa17c20d4f3000017c553b6f1e135b536949580ff37341680c25dc236cfe0ba1db8cfdfe619ce013656189ef0871b89f8
fetch https://gcc.gnu.org/pub/gcc/infrastructure/mpfr-4.2.2.tar.bz2 \
    0176e50808dcc07afbf5bc3e38bf9b7b21918e5f194aa0bfd860d99b00c470630aef149776c4be814a61c44269c3a5b9a4b0b1c0fcd4c9feb1459d8466452da8
fetch https://gcc.gnu.org/pub/gcc/infrastructure/mpc-1.3.1.tar.gz \
    4bab4ef6076f8c5dfdc99d810b51108ced61ea2942ba0c1c932d624360a5473df20d32b300fc76f2ba4aa2a97e1f275c9fd494a1ba9f07c4cb2ad7ceaeb1ae97

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$jobs" "$gcc_sha" <<'BUILD'
set -euo pipefail
jobs="$1"
digest="$2"
target=x86_64-silen-linux-gnu
export PATH="/work/tools/bin:$PATH"

if [[ -f tools/.gcc-source && "$(<tools/.gcc-source)" == "$digest" ]]; then
    "$target-gcc" -dumpmachine | grep -Fx "$target"
    printf 'Using cross GCC\n'
    exit
fi
[[ ! -e tools/.gcc-source ]] || { printf 'Cross GCC has a different source pin\n' >&2; exit 1; }
printf 'Building cross GCC\n'
scratch="$(mktemp -d /work/gcc-build-XXXXXXXX)"
trap 'printf "GCC build files: %s\n" "$scratch"' ERR
tar -xf sources/gcc-16.2.0.tar.xz -C "$scratch"
src="$scratch/gcc-16.2.0"
for spec in gmp-6.3.0.tar.bz2 mpfr-4.2.2.tar.bz2 mpc-1.3.1.tar.gz; do
    mkdir "$src/${spec%%-*}"
    tar -xf "sources/$spec" -C "$src/${spec%%-*}" --strip-components=1
done
mkdir "$scratch/build"
cd "$scratch/build"
"$src/configure" --prefix=/work/tools --target="$target" --with-sysroot=/work/sysroot \
    --with-newlib --without-headers --with-glibc-version=2.44 \
    --with-native-system-header-dir=/usr/include --enable-languages=c --disable-bootstrap \
    --disable-multilib --disable-nls --disable-shared --disable-decimal-float --disable-threads \
    --disable-libatomic --disable-libgomp --disable-libquadmath --disable-libssp \
    --disable-libstdcxx --disable-libsanitizer --disable-libvtv --disable-libgrust \
    CFLAGS='-O2 -g0' CXXFLAGS='-O2 -g0'
make -j"$jobs" all-gcc all-target-libgcc
make DESTDIR="$scratch/install" install-gcc install-target-libgcc
cp -a -- "$scratch/install/work/tools/." /work/tools/
"$target-gcc" -dumpmachine | grep -Fx "$target"
"$target-gcc" -x c -ffreestanding -nostdlib -static -o "$scratch/test" - <<'TEST'
void _start(void) { __asm__("mov $60, %%eax; xor %%edi, %%edi; syscall" ::: "rax", "rdi"); }
TEST
"$target-readelf" -h "$scratch/test" | grep 'Advanced Micro Devices X86-64'
"$scratch/test"
printf '%s\n' "$digest" > /work/tools/.gcc-source
cd /work
rm -rf -- "$scratch"
BUILD

printf 'Cross GCC available in %s/tools\n' "$work"
[[ "$stage" != cross-gcc ]] || exit 0

if [[ ! -f "$work/sysroot/.glibc-source" ]]; then
    read -r version revision < "$out/work/kernel/selected"
    revision="${revision:-1}"
    [[ "$version" =~ ^[1-9][0-9]*\.[0-9]+(\.[0-9]+)?$ && "$revision" =~ ^[1-9][0-9]*$ ]] ||
        die "invalid kernel package selection"
    header_archive="$out/packages/linux-headers-$version-$revision-x86_64.spk"
    "$out/work/spk" verify "$header_archive" || die "invalid kernel header package"
    install -d "$work/sysroot/usr/include" "$work/sysroot/usr/lib" "$work/sysroot/etc"
    tar --zstd -xf "$header_archive" --no-same-owner --no-same-permissions \
        --strip-components=3 -C "$work/sysroot/usr/include" 'root/usr/include/*'
    for spec in bin:usr/bin sbin:usr/bin lib:usr/lib lib64:usr/lib usr/lib64:lib; do
        [[ -L "$work/sysroot/${spec%%:*}" ]] || ln -s "${spec#*:}" "$work/sysroot/${spec%%:*}"
    done
fi

glibc=glibc-2.44.tar.xz
glibc_sha=37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667
source="$work/sources/$glibc"
if [[ ! -f "$source" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 -o "$source.part" "https://ftp.gnu.org/gnu/glibc/$glibc"
    mv -T -- "$source.part" "$source"
fi
printf '%s  %s\n' "$glibc_sha" "$source" | sha256sum -c -

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$glibc" "$jobs" "$glibc_sha" <<'BUILD'
set -euo pipefail
archive="$1"
jobs="$2"
digest="$3"
target=x86_64-silen-linux-gnu
export PATH="/work/tools/bin:$PATH"

check_glibc() {
    local dir
    dir="$(mktemp -d /work/glibc-test-XXXXXXXX)"
    "$target-gcc" -x c -o "$dir/test" - <<'TEST'
#include <stdio.h>
int main(void) { return puts("Silen glibc") < 0; }
TEST
    "$target-readelf" -l "$dir/test" | grep -F '/lib64/ld-linux-x86-64.so.2'
    /work/sysroot/lib64/ld-linux-x86-64.so.2 --inhibit-cache \
        --library-path /work/sysroot/usr/lib "$dir/test" | grep -Fx 'Silen glibc'
    rm -rf -- "$dir"
}
if [[ -f sysroot/.glibc-source && "$(<sysroot/.glibc-source)" == "$digest" ]]; then
    check_glibc
    printf 'Using cross glibc\n'
    exit
fi
[[ ! -e sysroot/.glibc-source ]] || { printf 'Cross glibc has a different source pin\n' >&2; exit 1; }
printf 'Building cross glibc\n'
scratch="$(mktemp -d /work/glibc-build-XXXXXXXX)"
trap 'printf "glibc build files: %s\n" "$scratch"' ERR
tar -xf "sources/$archive" -C "$scratch"
src="$scratch/${archive%.tar.xz}"
mkdir "$scratch/build"
cd "$scratch/build"
printf '%s\n' 'rootsbindir=/usr/bin' > configparms
"$src/configure" --prefix=/usr --host="$target" --build="$("$src/scripts/config.guess")" \
    --with-headers=/work/sysroot/usr/include --enable-kernel=5.10 --disable-werror \
    --disable-nscd --disable-profile libc_cv_slibdir=/usr/lib libc_cv_cxx_link_ok=no \
    CXX=false CFLAGS='-O2 -g0'
make -j"$jobs"
make DESTDIR=/work/sysroot install
check_glibc
printf '%s\n' "$digest" > /work/sysroot/.glibc-source
cd /work
rm -rf -- "$scratch"
BUILD

limits="$work/tools/lib/gcc/x86_64-silen-linux-gnu/16.2.0/include/limits.h"
if ! grep -Fxq '#include "syslimits.h"' "$limits"; then
    # The first GCC pass had no libc headers to wrap.
    gcc_headers="$(mktemp -d "$work/limits-XXXXXXXX")"
    tar -xf "$work/sources/gcc-16.2.0.tar.xz" -C "$gcc_headers" --strip-components=2 \
        gcc-16.2.0/gcc/limitx.h gcc-16.2.0/gcc/glimits.h gcc-16.2.0/gcc/limity.h
    cat "$gcc_headers"/{limitx,glimits,limity}.h > "$gcc_headers/limits.h"
    mv -T -- "$gcc_headers/limits.h" "$limits"
    rm -rf -- "$gcc_headers"
fi

printf 'Cross glibc sysroot available in %s/sysroot\n' "$work"
[[ "$stage" != cross-glibc ]] || exit 0
if [[ "$stage" == cross-cxx ]]; then
    . "$project/bootstrap/cxx.sh"
    exit
fi

fetch https://ftp.gnu.org/gnu/bash/bash-5.3.tar.gz \
    0d5cd86965f869a26cf64f4b71be7b96f90a3ba8b3d74e27e8e9d9d5550f31ba sha256sum
fetch https://ftp.gnu.org/gnu/coreutils/coreutils-9.11.tar.xz \
    394024eda0a5955217ceda9cd1201e65dc8fa3aa29c2951135a49521d57c3cc3 sha256sum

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
export CC="$target-gcc" CFLAGS='-O2 -g0'

scratch="$(mktemp -d /work/userland-build-XXXXXXXX)"
trap 'printf "Userland build files: %s\n" "$scratch"' ERR
cd "$scratch"
if [[ ! -x "$sysroot/usr/bin/bash" ]]; then
    tar -xf /work/sources/bash-5.3.tar.gz
    cd bash-5.3
    ./configure --prefix=/usr --host="$target" --build="$(support/config.guess)" \
        --without-bash-malloc --disable-nls bash_cv_getcwd_malloc=yes
    make -j"$jobs"
    make DESTDIR="$sysroot" install
    ln -s bash "$sysroot/usr/bin/sh"
    cd "$scratch"
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$sysroot/usr/lib" \
    "$sysroot/usr/bin/bash" --version | head -n1

if [[ ! -x "$sysroot/usr/bin/cat" ]]; then
    tar -xf /work/sources/coreutils-9.11.tar.xz
    cd coreutils-9.11
    ./configure --prefix=/usr --host="$target" --build="$(build-aux/config.guess)" \
        --disable-nls --without-gmp --without-openssl --without-selinux
    make -j"$jobs"
    make DESTDIR="$sysroot" install
    cd "$scratch"
fi
"$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$sysroot/usr/lib" \
    "$sysroot/usr/bin/cat" --version | head -n1

cd /work
rm -rf -- "$scratch"
BUILD

printf 'Cross-built Bash and Coreutils staged in %s/sysroot\n' "$work"
[[ "$stage" != cross-userland ]] || exit 0

. "$project/bootstrap/runtime.sh"
