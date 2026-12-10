fetch https://invisible-island.net/archives/ncurses/ncurses-6.6.tar.gz \
    355b4cbbed880b0381a04c46617b7656e362585d52e9cf84a67e2009b749ff11 sha256sum
fetch https://ftp.gnu.org/gnu/nano/nano-8.7.1.tar.xz \
    76f0dcb248f2e2f1251d4ecd20fd30fb400a360a3a37c6c340e0a52c2d1cdedf sha256sum
fetch https://codeload.github.com/vim/vim/tar.gz/refs/tags/v9.1.1900 \
    98685e31e3dd8acb150febeb8721f344643c1973c0e82d1f2df1a5d2cdc855b4 sha256sum
fetch https://codeload.github.com/fastfetch-cli/fastfetch/tar.gz/refs/tags/2.72.0 \
    7d5964e7e91a2bc04725cf8fb7f4b0481d528e797dbf2ef60a095cc1b82123e7 sha256sum
fetch https://oldmanprogrammer.net/tar/tree/tree-2.2.1.tgz \
    68ac45dc78c0c311ada06200ffc3c285e74223ba208061f8d15ffac25e44b2ec sha256sum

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
scratch="$(mktemp -d /work/terminal-build-XXXXXXXX)"
trap 'printf "Terminal app build files: %s\n" "$scratch"' ERR
if [[ ! -e "$sysroot/usr/lib/libncursesw.so.6" ]]; then
    tar -xf /work/sources/ncurses-6.6.tar.gz -C "$scratch"
    (
        cd "$scratch/ncurses-6.6"
        ./configure --prefix=/usr --host="$target" --build="$(./config.guess)" \
            --with-shared --without-normal --without-ada --without-debug --without-cxx \
            --without-cxx-binding --without-progs --enable-widec --enable-pc-files \
            --with-pkg-config-libdir=/usr/lib/pkgconfig
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
if [[ ! -x "$sysroot/usr/bin/nano" ]]; then
    tar -xf /work/sources/nano-8.7.1.tar.xz -C "$scratch"
    (
        cd "$scratch/nano-8.7.1"
        CPPFLAGS=-DNCURSES_WIDECHAR ./configure --prefix=/usr --host="$target" \
            --enable-utf8 --disable-nls --disable-libmagic
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
if [[ ! -x "$sysroot/usr/bin/vim" ]]; then
    tar -xf /work/sources/v9.1.1900 -C "$scratch"
    (
        cd "$scratch/vim-9.1.1900"
        ./configure --prefix=/usr --host="$target" --with-features=normal \
            --with-tlib=ncursesw --enable-gui=no --without-x --disable-nls \
            vim_cv_toupper_broken=no vim_cv_terminfo=yes vim_cv_tgetent=zero \
            vim_cv_getcwd_broken=no vim_cv_stat_ignores_slash=no vim_cv_memmove_handles_overlap=yes
        make -j"$jobs"
        make DESTDIR="$sysroot" install
    )
fi
if [[ ! -x "$sysroot/usr/bin/fastfetch" ]]; then
    tar -xf /work/sources/2.72.0 -C "$scratch"
    cmake -S "$scratch/fastfetch-2.72.0" -B "$scratch/fastfetch" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=x86_64 \
        -DCMAKE_C_COMPILER="/work/tools/bin/$CC" -DCMAKE_FIND_ROOT_PATH="$sysroot" \
        -DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY \
        -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY \
        -DENABLE_ZLIB=OFF -DENABLE_LTO=OFF -DBUILD_FLASHFETCH=OFF -DSET_TWEAK=OFF -DENABLE_LIBZFS=OFF
    cmake --build "$scratch/fastfetch" --parallel "$jobs"
    DESTDIR="$sysroot" cmake --install "$scratch/fastfetch"
fi
if [[ ! -x "$sysroot/usr/bin/tree" ]]; then
    tar -xf /work/sources/tree-2.2.1.tgz -C "$scratch"
    make -C "$scratch/tree-2.2.1" -j"$jobs" CC="$CC"
    install -Dm755 "$scratch/tree-2.2.1/tree" "$sysroot/usr/bin/tree"
    install -Dm644 "$scratch/tree-2.2.1/LICENSE" "$sysroot/usr/share/licenses/tree/LICENSE"
fi
for tool in nano vim fastfetch tree; do
    "$sysroot/lib64/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$sysroot/usr/lib" \
        "$sysroot/usr/bin/$tool" --version | sed -n '1p'
done
rm -rf -- "$scratch"
BUILD
