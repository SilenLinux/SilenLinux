cxx="$work/cxx-tools"
[[ "$(realpath -m -- "$cxx")" == "$cxx" ]] || die "unsafe C++ toolchain path"
key="$( {
    sha256sum < "$project/bootstrap/cxx.sh"
    sha256sum "$work/tools/.binutils-source" "$work/tools/.gcc-source" "$work/sysroot/usr/lib/libc.so.6"
    podman image inspect --format '{{.Id}}' "$image"
} | sha256sum | cut -d' ' -f1)"
if [[ ! -x "$cxx/bin/x86_64-silen-linux-gnu-g++" || ! -f "$cxx/.inputs" || "$(cat "$cxx/.inputs")" != "$key" ]]; then
    "$project/bootstrap/environment.sh" resources 14
fi

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:z" -w /work \
    "$image" bash -s -- "$jobs" "$key" <<'BUILD'
set -euo pipefail
jobs="$1"
key="$2"
target=x86_64-silen-linux-gnu
export PATH="/work/tools/bin:$PATH"

check_cxx() {
    local toolchain="$1" testdir libstdcxx libgcc
    testdir="$(mktemp -d /work/cxx-test-XXXXXXXX)"
    "$toolchain/bin/$target-g++" -x c++ -o "$testdir/probe" - <<'CXX'
#include <iostream>
#include <stdexcept>
#include <thread>

int main()
{
    std::thread task([] {
        try {
            throw std::runtime_error("Silen C++");
        } catch (const std::exception &error) {
            std::cout << error.what() << '\n';
        }
    });
    task.join();
}
CXX
    libstdcxx="$("$toolchain/bin/$target-g++" -print-file-name=libstdc++.so)"
    libgcc="$("$toolchain/bin/$target-g++" -print-file-name=libgcc_s.so.1)"
    [[ -f "$libstdcxx" && -f "$libgcc" ]]
    /work/sysroot/lib64/ld-linux-x86-64.so.2 --inhibit-cache \
        --library-path "${libstdcxx%/*}:${libgcc%/*}:/work/sysroot/usr/lib" "$testdir/probe" |
        grep -Fx 'Silen C++'
    rm -rf -- "$testdir"
}

if [[ -x cxx-tools/bin/$target-g++ && -f cxx-tools/.inputs && "$(<cxx-tools/.inputs)" == "$key" ]]; then
    check_cxx /work/cxx-tools
    printf 'Using cross C++ toolchain\n'
    exit
fi

printf 'Building cross C++ toolchain\n'
scratch="$(mktemp -d /work/cxx-build-XXXXXXXX)"
trap 'printf "C++ toolchain build files: %s\n" "$scratch"' ERR
tar -xf sources/gcc-16.2.0.tar.xz -C "$scratch"
src="$scratch/gcc-16.2.0"
for spec in gmp-6.3.0.tar.bz2 mpfr-4.2.2.tar.bz2 mpc-1.3.1.tar.gz; do
    mkdir "$src/${spec%%-*}"
    tar -xf "sources/$spec" -C "$src/${spec%%-*}" --strip-components=1
done
mkdir "$scratch/build"
cd "$scratch/build"
"$src/configure" --prefix=/work/cxx-tools --target="$target" --with-sysroot=/work/sysroot \
    --with-native-system-header-dir=/usr/include --with-as="/work/tools/bin/$target-as" \
    --with-ld="/work/tools/bin/$target-ld" --enable-languages=c,c++ --enable-threads=posix \
    --disable-bootstrap --disable-multilib --disable-nls --disable-libatomic --disable-libgomp \
    --disable-libquadmath --disable-libssp --disable-libsanitizer --disable-libvtv --disable-libgrust \
    CFLAGS='-O2 -g0' CXXFLAGS='-O2 -g0'
make -j"$jobs" all-gcc all-target-libgcc all-target-libstdc++-v3
make DESTDIR="$scratch/install" install-gcc install-target-libgcc install-target-libstdc++-v3
check_cxx "$scratch/install/work/cxx-tools"
printf '%s\n' "$key" > "$scratch/install/work/cxx-tools/.inputs"
if [[ -d /work/cxx-tools ]]; then mv -T -- /work/cxx-tools "$scratch/previous"; fi
if ! mv -T -- "$scratch/install/work/cxx-tools" /work/cxx-tools; then
    if [[ -d "$scratch/previous" ]]; then mv -T -- "$scratch/previous" /work/cxx-tools; fi
    exit 1
fi
cd /work
rm -rf -- "$scratch"
printf 'Cross C++ toolchain available in /work/cxx-tools\n'
BUILD
