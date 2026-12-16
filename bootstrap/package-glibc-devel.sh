#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
work="$out/work/bootstrap"
image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
version=2.44
digest=37f600f2bef3c5e8300147059568b2a2e40a7ad6ccc65ce942556d49429cc667
archive="glibc-devel-$version-2-x86_64.spk"
previous="$out/packages/glibc-devel-$version-1-x86_64.spk"
sysroot="$work/sysroot"

[[ "$(<"$sysroot/.glibc-source")" == "$digest" ]]
printf '%s  %s\n' "$digest" "$work/sources/glibc-$version.tar.xz" | sha256sum -c -
scratch="$(mktemp -d "$work/glibc-devel-XXXXXXXX")"
trap 'printf "glibc development packaging files: %s\n" "$scratch" >&2' ERR
"$out/work/spk" verify "$previous"
"$sysroot/usr/lib/ld-linux-x86-64.so.2" --library-path "$sysroot/usr/lib" \
    "$sysroot/usr/bin/zstd" -dc "$previous" | tar -xf - -C "$scratch"
podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w "/work/${scratch##*/}" \
    "$image" bash -s -- "$version" "${JOBS:-4}" <<'BUILD'
set -euo pipefail
version=$1
export PATH="/work/tools/bin:$PATH"
target=x86_64-silen-linux-gnu
tar -xf "/work/sources/glibc-$version.tar.xz"
src="$PWD/glibc-$version"
mkdir build
cd build
"$src/configure" --prefix=/usr --host="$target" --build="$("$src/scripts/config.guess")" \
    --with-headers=/work/sysroot/usr/include --enable-kernel=5.10 --disable-werror \
    --disable-nscd --disable-profile libc_cv_slibdir=/usr/lib libc_cv_cxx_link_ok=no \
    CXX=false CFLAGS='-O2 -g0'
make -j"$2" DESTDIR="$PWD/../root" install-headers
cp -- /work/sysroot/usr/include/gnu/stubs*.h ../root/usr/include/gnu/
BUILD
test -s "$scratch/root/usr/include/stdio.h"
test -s "$scratch/root/usr/include/bits/stdio_lim.h"
sed '/^installed_size = /d; s/^release = 1$/release = 2/' "$scratch/metadata.toml" > "$scratch/glibc-devel.toml"
(cd -- "$scratch"; "$out/work/spk" pack glibc-devel.toml root)
"$out/work/spk" verify "$scratch/$archive"
if [[ -f "$out/packages/$archive" ]]; then
    cmp -- "$out/packages/$archive" "$scratch/$archive"
else
    mv -T -- "$scratch/$archive" "$out/packages/$archive"
fi
rm -rf -- "$scratch"
sha256sum "$out/packages/$archive"
