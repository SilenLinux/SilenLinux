#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
if (($# != 2)); then
    printf 'Usage: %s NATIVE_BUILD STAGED_TARGET_ROOT\n' "$0" >&2
    exit 2
fi
build="$(realpath -e -- "$1")"
runtime="$(realpath -e -- "$2")"
target=x86_64-silen-linux-gnu
version=16.2.0
release=2
native="$build/install/usr"
gcc_lib="lib/gcc/$target/$version"
[[ -f "$build/native-gcc.verified" && -x "$native/libexec/gcc/$target/$version/cc1plus" ]]
[[ -f "$runtime/usr/include/c++/$version/$target/bits/c++config.h" ]]
loader="$out/work/bootstrap/sysroot/usr/lib/ld-linux-x86-64.so.2"
[[ "$("$loader" --library-path "${loader%/*}" "$native/bin/gcc" -dumpmachine)" == "$target" ]]
[[ "$("$loader" --library-path "${loader%/*}" "$native/bin/gcc" -dumpfullversion)" == "$version" ]]
scratch="$(mktemp -d "$out/work/package-native-gcc-XXXXXXXX")"
trap 'printf "Native GCC packaging files: %s\n" "$scratch" >&2' ERR
mkdir -p "$scratch/root/usr"
cp -a --reflink=auto "$native"/. "$scratch/root/usr/"
cp -a --reflink=auto "$runtime/usr/include/c++" "$scratch/root/usr/include/"
cp -a --reflink=auto "$runtime/usr/$gcc_lib/"{libgcc.a,libgcc_eh.a,libgcov.a,crtbegin.o,crtbeginS.o,crtbeginT.o,crtend.o,crtendS.o,crtfastmath.o} \
    "$scratch/root/usr/$gcc_lib/"
ln -s gcc "$scratch/root/usr/bin/cc"
ln -s libstdc++.so.6 "$scratch/root/usr/lib/libstdc++.so"
ln -s libatomic.so.1 "$scratch/root/usr/lib/libatomic.so"
ln -s libgcc_s.so.1 "$scratch/root/usr/lib/libgcc_s.so"
cp -a --reflink=auto "$runtime/usr/lib/"{libgcc_s_asneeded.so,libatomic.a,libatomic_asneeded.a,libatomic_asneeded.so} \
    "$scratch/root/usr/lib/"
install -Dm644 "$build/gcc-$version/COPYING3" "$scratch/root/usr/share/licenses/gcc/COPYING3"
install -Dm644 "$build/gcc-$version/COPYING.RUNTIME" "$scratch/root/usr/share/licenses/gcc/COPYING.RUNTIME"
cat > "$scratch/metadata.toml" <<META
name = "gcc"
version = "$version"
release = $release
architecture = "x86_64"
description = "Native Silen GNU C and C++ compiler and standard library headers"
license = "GPL-3.0-or-later WITH GCC-exception-3.1"
upstream_url = "https://gcc.gnu.org/"
depends = ["binutils", "glibc-devel", "libatomic", "libgcc", "libstdc++", "linux-headers"]
META
archive="gcc-$version-$release-x86_64.spk"
(cd -- "$scratch"; "$out/work/spk" pack metadata.toml root)
"$out/work/spk" verify "$scratch/$archive"
if [[ -f "$out/packages/$archive" ]]; then
    cmp -- "$out/packages/$archive" "$scratch/$archive"
else
    mv -T -- "$scratch/$archive" "$out/packages/$archive"
fi
rm -rf -- "$scratch"
sha256sum "$out/packages/$archive"
