#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
work="$out/work/iso"
root="$out/rootfs"
image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
jobs="${JOBS:-$(nproc)}"
die() { printf 'iso: %s\n' "$*" >&2; exit 1; }
hash_tree() {
    tar --sort=name --format=gnu --mtime=@0 --owner=0 --group=0 --numeric-owner "$@" -cf - . |
        sha256sum | cut -d' ' -f1
}
list_package_files() {
    "$root/usr/lib/ld-linux-x86-64.so.2" --library-path "$root/usr/lib" \
        "$root/usr/bin/zstd" -dc -- "$1" | tar -tf -
}
build_qt_app() {
    local src="$1" build="$2" binary="$3" key
    key="$( { hash_tree -C "$src"; podman image inspect --format '{{.Id}}' "$image"; } |
        sha256sum | cut -d' ' -f1)"
    if [[ -f "$build/inputs" && "$(<"$build/inputs")" == "$key" && -x "$build/$binary" ]]; then
        return
    fi
    install -d "$build"
    podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        --userns=keep-id --user "$(id -u):$(id -g)" --env JOBS="$jobs" \
        -v "$src:/src:ro,z" -v "$build:/build:rw,z" -w /build "$image" bash -ec '
            cmake -S /src -B /build -G Ninja -DCMAKE_BUILD_TYPE=Release >/build/configure.log
            cmake --build /build -j"$JOBS"' || die "failed to build $binary"
    [[ -x "$build/$binary" ]] || die "Qt build did not produce $binary"
    printf '%s\n' "$key" > "$build/inputs"
}
stage_console_tools() {
    local version=2.10.0 digest=6e5ca4f8d76ee9e3a8db700b667f13e12aac9933828a64e1aaad93d26be9b479
    local xkb_digest=b50339154ec5351fe985cfa874cd3367e1e656b2688a1f23f3ed856fbb94d6f2
    local source="$work/sources/kbd-$version.tar.xz"
    local xkb_source="$out/cache/sources/graphics/libxkbcommon-1.13.3.tar.gz"
    local build="$scratch/kbd-build" payload="$scratch/kbd" key cache
    key="$( {
        printf '%s\n' "$digest" "$xkb_digest"
        sha256sum < "$project/iso/kbd-xkb.patch"
        sha256sum < "$scratch/root/usr/lib/libxkbcommon.so.0"
        podman image inspect --format '{{.Id}}' "$image"
        sed -n '/^stage_console_tools() {$/,/^}$/p' "$project/iso/build.sh"
    } | sha256sum | cut -d' ' -f1)"
    cache="$out/cache/kbd-$key.tar"
    install -d "$payload"
    if [[ -s "$cache" && -f "$cache.sha256" && "$(cat "$cache.sha256")" == "$(sha256sum < "$cache")" ]]; then
        tar -xf "$cache" -C "$payload"
    else
        if [[ ! -f "$source" || "$(sha256sum < "$source")" != "$digest  -" ]]; then
            curl -fsSL "https://cdn.kernel.org/pub/linux/utils/kbd/kbd-$version.tar.xz" -o "$scratch/kbd.tar.xz"
            [[ "$(sha256sum < "$scratch/kbd.tar.xz")" == "$digest  -" ]] || die "kbd source checksum failed"
            mv -T "$scratch/kbd.tar.xz" "$source"
        fi
        if [[ ! -f "$xkb_source" || "$(sha256sum < "$xkb_source")" != "$xkb_digest  -" ]]; then
            install -d "${xkb_source%/*}"
            curl -fsSL 'https://codeload.github.com/xkbcommon/libxkbcommon/tar.gz/refs/tags/xkbcommon-1.13.3' \
                -o "$scratch/xkb.tar.gz"
            [[ "$(sha256sum < "$scratch/xkb.tar.gz")" == "$xkb_digest  -" ]] || die "libxkbcommon source checksum failed"
            mv -T "$scratch/xkb.tar.gz" "$xkb_source"
        fi
        install -d "$build"
        tar -xf "$source" --strip-components=1 -C "$build"
        patch --directory="$build" --strip=1 < "$project/iso/kbd-xkb.patch"
        tar -xf "$xkb_source" --strip-components=1 -C "$build" --wildcards '*/include/xkbcommon/*.h'
        cp -L "$scratch/root/usr/lib/libxkbcommon.so.0" "$build/"
        podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
            --userns=keep-id --user "$(id -u):$(id -g)" -v "$build:/build:rw,z" -w /build "$image" \
            bash -ec '
                XKBCOMMON_CFLAGS=-I/build/include XKBCOMMON_LIBS=/build/libxkbcommon.so.0 \
                    ./configure --prefix=/usr --enable-xkb --disable-vlock --disable-tests --disable-nls \
                    --without-zstd --without-zlib --without-bzip2 --without-lzma >configure.log
                make -j"$1" -C src
            ' _ "$jobs"
        LD_LIBRARY_PATH="$build" "$build/src/loadkeys" --help 2>&1 | grep -- --xkb-layout >/dev/null
        install -Dm755 "$build/src/loadkeys" "$payload/usr/bin/loadkeys"
        install -Dm644 "$build/COPYING" "$payload/usr/share/licenses/kbd/COPYING"
        tar -cf "$scratch/kbd-cache.tar" -C "$payload" .
        sha256sum < "$scratch/kbd-cache.tar" > "$scratch/kbd-cache.sha256"
        mv -T "$scratch/kbd-cache.tar" "$cache"
        mv -T "$scratch/kbd-cache.sha256" "$cache.sha256"
    fi
    cat > "$scratch/kbd.toml" <<META
name = "kbd"
version = "$version"
release = 1
architecture = "x86_64"
description = "Linux console keymap loader"
license = "GPL-2.0-or-later"
upstream_url = "https://kbd-project.org/"
depends = ["glibc", "libxkbcommon", "xkeyboard-config"]
META
    pack_runtime kbd "$version" "$payload" "$scratch/kbd.toml"
}

stage_qt_runtime() {
    local runtime="$out/work/qt6-runtime" key
    key="$( { podman image inspect --format '{{.Id}}' "$image"; sed -n '/^stage_qt_runtime() {$/,/^}$/p' "$project/iso/build.sh"; } |
        sha256sum | cut -d' ' -f1)"
    if [[ -f "$runtime/inputs" && "$(<"$runtime/inputs")" == "$key" &&
          -f "$runtime/lib/libQt6Core.so.6" && -f "$runtime/plugins/platforms/libqxcb.so" ]]; then
        return
    fi
    rm -rf -- "$runtime"
    install -d "$runtime"
    podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        --userns=keep-id --user "$(id -u):$(id -g)" -v "$runtime:/qt:rw,z" "$image" bash -ec '
        set -euo pipefail
        install -d /qt/lib /qt/plugins/platforms /qt/plugins/xcbglintegrations
        libs=(libQt6Core.so.6 libQt6DBus.so.6 libQt6Gui.so.6 libQt6Widgets.so.6 libQt6XcbQpa.so.6
            libICE.so.6 libSM.so.6 libatomic.so.1 libb2.so.1 libbrotlicommon.so.1 libbrotlidec.so.1
            libdouble-conversion.so.3 libgomp.so.1 libgraphite2.so.3 libicudata.so.76 libicui18n.so.76
            libicuuc.so.76 libmd4c.so.0 libpcre2-16.so.0 libxcb-cursor.so.0 libxcb-icccm.so.4
            libxcb-image.so.0 libxcb-keysyms.so.1 libxcb-render-util.so.0 libxcb-util.so.1)
        plugins=(platforms/libqxcb.so platforms/libqoffscreen.so xcbglintegrations/libqxcb-glx-integration.so)
        install -d /qt/licenses
        for lib in "${libs[@]}"; do
            cp -L "/usr/lib/x86_64-linux-gnu/$lib" /qt/lib/
        done
        for plugin in "${plugins[@]}"; do
            cp -L "/usr/lib/x86_64-linux-gnu/qt6/plugins/$plugin" "/qt/plugins/$plugin"
        done
        {
            for lib in "${libs[@]}"; do
                readlink -f "/usr/lib/x86_64-linux-gnu/$lib"
            done
            printf "/usr/lib/x86_64-linux-gnu/qt6/plugins/%s\n" "${plugins[@]}"
        } | sed "s|^/usr/lib/|*/lib/|" | xargs dpkg-query -S |
            cut -d: -f1 | sort -u > /qt/licenses/packages
        while read -r pkg; do
            install -m644 "/usr/share/doc/$pkg/copyright" "/qt/licenses/$pkg.copyright"
            dpkg-query -W -f="\${Package}\t\${Version}\t\${source:Package}\t\${source:Version}\n" "$pkg"
        done </qt/licenses/packages |
            awk -F "\t" "{ print \$0 \"\thttps://snapshot.debian.org/package/\" \$3 \"/\" \$4 \"/\" }" \
                > /qt/licenses/packages.tsv
        rm /qt/licenses/packages
        install -m644 /usr/share/common-licenses/{GPL-3,LGPL-3} /qt/licenses/
    '
    printf '%s\n' "$key" > "$runtime/inputs"
}

profile="${1:-standard}"
case "$profile" in
    standard) name=silen-linux-x86_64.iso ;;
    nvidia) name=silen-linux-nvidia-x86_64.iso ;;
    nvidia-legacy) name=silen-linux-nvidia-legacy-x86_64.iso ;;
    *) die "unknown live profile $profile" ;;
esac
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || die "JOBS must be a positive integer"
[[ "$(realpath -m -- "$root")" == "$root" ]] || die "unsafe root filesystem path"
[[ -f "$root/usr/lib/systemd/systemd" && -x "$root/usr/bin/bash" ]] ||
    die "independent root filesystem is missing"
grep -Eq '^ID=(silen|"silen")$' "$root/usr/lib/os-release" && ! grep -q '^ID_LIKE=' "$root/usr/lib/os-release" ||
    die "root filesystem must identify as independent Silen"
[[ -x "$out/work/spk" ]] || die "the pinned SPK binary is missing"
[[ -x "$root/usr/bin/dracut" ]] ||
    die "the independent root does not contain Dracut and its runtime dependencies"
[[ -x "$root/usr/lib/ld-linux-x86-64.so.2" && -x "$root/usr/bin/zstd" ]] ||
    die "the independent root does not contain the loader and zstd needed to list packages"
read -r glibc_version < "$out/work/bootstrap/glibc-version" || die "missing glibc build version"
[[ "$glibc_version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || die "invalid glibc version"
[[ -f "$out/work/kernel/selected" ]] || die "no kernel selected by the build controller"
read -r version revision < "$out/work/kernel/selected"
revision="${revision:-1}"
[[ "$version" =~ ^[1-9][0-9]*\.[0-9]+(\.[0-9]+)?$ && "$revision" =~ ^[1-9][0-9]*$ ]] ||
    die "invalid kernel package selection"
kernel="$out/packages/linux-$version-$revision-x86_64.spk"
[[ -f "$kernel" ]] || die "kernel package $kernel is missing"
kernel_headers="$out/packages/linux-headers-$version-$revision-x86_64.spk"
[[ -f "$kernel_headers" ]] || die "kernel headers package $kernel_headers is missing"
wifi_firmware="$("$project/bootstrap/firmware.sh" wifi filename)"
graphics_firmware="$("$project/bootstrap/firmware.sh" graphics filename)"
for package in "$wifi_firmware" "$graphics_firmware"; do
    [[ -f "$package" ]] || die "firmware package $package is missing"
done
for dir in "$work" "$work/sources" "$out/cache" "$out/logs" "$out/packages" "$out/iso"; do
    [[ "$(realpath -m -- "$dir")" == "$dir" ]] || die "unsafe directory $dir"
    mkdir -p -- "$dir"
done
exec 9>"$work/lock"
flock 9
[[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] || die "rootless Podman is required"
desktop="$out/packages/desktop.list"
if [[ ! -e "$desktop" ]] && compgen -G "$out/packages/cosmic-panel-*.spk" >/dev/null; then
    desktop="$project/config/desktop.list"
fi
[[ -f "$desktop" ]] || die "stage the COSMIC package archives before building $profile"
desktop_packages=()
[[ "$(realpath -m -- "$desktop")" == "$desktop" ]] || die "unsafe desktop package list path"
while IFS= read -r archive || [[ -n "$archive" ]]; do
    [[ -z "$archive" ]] && continue
    [[ "$archive" =~ ^[a-z0-9][a-z0-9+_.-]+-x86_64\.spk$ ]] || die "invalid desktop package entry $archive"
    [[ -f "$out/packages/$archive" && ! -L "$out/packages/$archive" ]] ||
        die "desktop package $archive is missing"
    desktop_packages+=("$out/packages/$archive")
done < "$desktop"
(("${#desktop_packages[@]}")) || die "desktop package list is empty"
read_release_packages() {
    local list="$1" tag digest archive package tmp
    while read -r tag digest archive || [[ -n "$tag$digest$archive" ]]; do
        [[ -z "$tag$digest$archive" ]] && continue
        [[ "$tag" =~ ^(packages-[0-9.]+|index-[0-9]+|local)$ && "$digest" =~ ^[0-9a-f]{64}$ &&
           "$archive" =~ ^[a-z0-9][a-z0-9+_.-]+-x86_64\.spk$ ]] || die "invalid package entry in $list"
        package="$out/packages/$archive"
        if [[ ! -f "$package" ]]; then
            [[ "$tag" != local ]] || die "stage the existing $archive in out/packages"
            tmp="$(mktemp "$out/packages/live-XXXXXXXX")"
            if ! curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 -o "$tmp" \
                "https://github.com/SilenLinux/packages/releases/download/$tag/$archive" ||
                [[ "$(sha256sum < "$tmp")" != "$digest  -" ]]; then
                unlink "$tmp"
                die "failed to fetch verified package $archive"
            fi
            mv -T -- "$tmp" "$package"
        fi
        [[ ! -L "$package" && "$(sha256sum < "$package")" == "$digest  -" ]] || die "invalid $archive"
        release_packages+=("$package")
    done < "$list"
}
release_packages=()
read_release_packages "$project/config/live-packages"
live_packages=("${release_packages[@]}")
release_packages=()
read_release_packages "$project/config/default-desktop.list"
default_packages=("${release_packages[@]}")
release_packages=()
read_release_packages "$project/config/installer-packages.list"
installer_packages=("${release_packages[@]}")
release_packages=()
read_release_packages "$project/config/flatpak/packages.list"
flatpak_packages=("${release_packages[@]}")
base_packages=()
while read -r digest archive || [[ -n "$digest$archive" ]]; do
    [[ -z "$digest" && -z "$archive" ]] && continue
    [[ "$digest" =~ ^[0-9a-f]{64}$ &&
       "$archive" =~ ^[a-z0-9][a-z0-9+_.-]+-x86_64\.spk$ ]] || die "invalid base package entry"
    package="$out/packages/$archive"
    [[ -f "$package" && ! -L "$package" &&
       "$(sha256sum < "$package")" == "$digest  -" ]] || die "invalid base package $archive"
    base_packages+=("$package")
done < "$project/config/base-packages.list"
(("${#base_packages[@]}")) || die "base package list is empty"
nvidia_packages=()
if [[ "$profile" != standard ]]; then
    userspace="$("$project/bootstrap/nvidia.sh" "$profile" filename)"
    module="$("$project/bootstrap/nvidia.sh" "$profile" modules-filename "$version" "$revision")"
    "$project/bootstrap/nvidia.sh" "$profile"
    "$project/bootstrap/nvidia.sh" "$profile" modules "$version" "$revision"
    nvidia_packages+=("$module" "$userspace")
fi
log="$(mktemp "$out/logs/iso-XXXXXXXX.log")"
printf 'ISO build log: %s\n' "$log"
exec > >(tee -a "$log") 2>&1

plan_packages() {
    local package phase=base
    local -A base_paths=() profile_paths=()
    local -a plan=()
    for package in "${base_packages[@]}"; do base_paths[$package]=1; done
    for package in "${nvidia_packages[@]}"; do profile_paths[$package]=1; done
    "$out/work/spk" plan "$out/packages/glibc-$glibc_version-1-x86_64.spk" \
        "$out/packages/"{zlib-1.3.1,libffi-3.8.3,expat-2.11.0}-1-x86_64.spk \
        "${base_packages[@]}" "${live_packages[@]}" "$kernel" "$kernel_headers" "$wifi_firmware" "$graphics_firmware" \
        "${desktop_packages[@]}" "${default_packages[@]}" "${installer_packages[@]}" \
        "${flatpak_packages[@]}" "${nvidia_packages[@]}" > "$scratch/assembly-plan"
    mapfile -t plan < "$scratch/assembly-plan"
    base_packages=()
    common=()
    nvidia_packages=()
    for package in "${plan[@]:4}"; do
        if [[ -v base_paths[$package] ]]; then
            [[ "$phase" == base ]] || die "base package ${package##*/} needs a package outside the base manifest"
            base_packages+=("$package")
        elif [[ -v profile_paths[$package] ]]; then
            phase=profile
            nvidia_packages+=("$package")
        else
            [[ "$phase" != profile ]] || die "shared package ${package##*/} needs a profile-specific package"
            phase=common
            common+=("$package")
        fi
    done
}

archive=grub-2.14.tar.xz
signer=BE5C23209ACDDACEB20DB0A28C8189F1988C2166
if [[ ! -x "$work/grub/bin/grub-mkstandalone" ]]; then
    download() {
        local url="$1" dest="$2"
        if [[ ! -f "$dest" ]]; then
            curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 -o "$dest.part" "$url"
            mv -T -- "$dest.part" "$dest"
        fi
    }
    source="$work/sources/$archive"
    download "https://ftp.gnu.org/gnu/grub/$archive" "$source"
    download "https://ftp.gnu.org/gnu/grub/$archive.sig" "$source.sig"
    download "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$signer" "$work/sources/$signer.asc"
    keys="$(mktemp -d "$work/keys-XXXXXXXX")"
    gpg --no-options --homedir "$keys" --batch --import "$work/sources/$signer.asc"
    gpg --no-options --homedir "$keys" --batch --export "$signer" > "$keys/trusted.gpg"
    gpgv --homedir "$keys" --keyring trusted.gpg --status-fd 1 "$source.sig" "$source" |
        awk -v expected="$signer" '$2 == "VALIDSIG" && $NF == expected {valid=1} END {exit !valid}'
    rm -rf -- "$keys"
    podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:Z" -w /work \
        "$image" bash -s -- "$archive" "$jobs" <<'BUILD'
set -euo pipefail
scratch="$(mktemp -d /work/grub-build-XXXXXXXX)"
trap 'printf "GRUB build files: %s\n" "$scratch"' ERR
tar -xf "sources/$1" -C "$scratch"
cd "$scratch/${1%.tar.xz}"
./configure --prefix=/work/grub --target=x86_64 --with-platform=efi \
    --disable-werror --disable-nls --disable-device-mapper --disable-grub-mkfont \
    --disable-efiemu --disable-grub-themes
make -j"$2"
make DESTDIR="$scratch/install" install
"$scratch/install/work/grub/bin/grub-mkstandalone" --version
mv -T -- "$scratch/install/work/grub" /work/grub
cd /work
rm -rf -- "$scratch"
BUILD
fi
build_qt_app "$project/installer" "$out/work/installer-build" silen-installer
build_qt_app "$project/welcome" "$out/work/welcome-build" silen-welcome
stage_qt_runtime
installer_bin="$out/work/installer-build/silen-installer"
welcome_bin="$out/work/welcome-build/silen-welcome"
greeter_dir="$out/work/graphics/cosmic/target/x86_64-unknown-linux-gnu/release"
greetd_bin="$out/work/greeter-build/greetd"
for file in "$installer_bin" "$welcome_bin" "$greetd_bin" \
    "$greeter_dir/cosmic-greeter" "$greeter_dir/cosmic-greeter-daemon"; do
    [[ -x "$file" ]] || die "missing graphical component $file"
done
stamp="$work/$name.inputs"
inputs="$( {
    hash_tree -C "$root"
    sha256sum "$project/config/repository.toml" "$project/config/live-packages" "$project/config/base-packages.list" \
        "$project/config/default-desktop.list" "$project/config/mimeapps.list" "${default_packages[@]}" \
        "${live_packages[@]}" "${base_packages[@]}" "$kernel" "$wifi_firmware" "$graphics_firmware" "${desktop_packages[@]}" "${nvidia_packages[@]}" \
        "$out/work/spk" "$project/iso/build.sh" "$project/iso/kbd-xkb.patch" "$project/iso/qt-runtime-notice.txt" "$project/config/fastfetch/"*
    sha256sum "$project/installer/silen-installer-autostart.desktop"
    sha256sum "$project/installer/install-system" "$project/config/installer-packages.list" "${installer_packages[@]}" \
        "$project/installer"/*.cpp "$project/installer"/*.h "$project/installer/CMakeLists.txt" \
        "$project/installer/silen-installer.desktop" "$project/installer/silen-installer-run" \
        "$project/installer/artwork/silen.svg" "$project/installer/artwork/silen-icon.png" \
        "$project/welcome/main.cpp" "$project/welcome/CMakeLists.txt" \
        "$project/welcome/org.silenlinux.Welcome.desktop" \
        "$project/welcome/org.silenlinux.Welcome.autostart.desktop" \
        "$project/welcome/silen-welcome-run" "$project/welcome/artwork/org.silenlinux.Welcome.png" \
        "$project/greeter/cosmic-greeter.toml" "$project/greeter/cosmic-greeter.service" \
        "$project/greeter/cosmic-greeter-daemon.service" "$project/greeter/cosmic-greeter.pam" \
        "$project/greeter/greetd-greeter.pam" \
        "$project/greeter/cosmic-greeter.sysusers" "$project/greeter/cosmic-greeter.tmpfiles" \
        "$project/greeter/cosmic-greeter-start" "$project/greeter/com.system76.CosmicGreeter.conf" \
        "$installer_bin" "$welcome_bin" "$greetd_bin" \
        "$greeter_dir/cosmic-greeter" "$greeter_dir/cosmic-greeter-daemon"
    hash_tree -C "$out/work/qt6-runtime"
    hash_tree -C "$project/config/flatpak"
    hash_tree -C "$project/config/cursor"
    sha256sum "$project/iso/build-cursor.py"
    hash_tree -C "$project/wallpapers"
    sha256sum "${flatpak_packages[@]}" "$project/config/bash/bash.bashrc" "$project/config/desktop-environment.conf"
    sha256sum "$out/work/bootstrap/glibc-version"
    hash_tree -C "$work/grub"
    podman image inspect --format '{{.Id}}' "$image"
} | sha256sum | cut -d' ' -f1)"
if [[ -f "$stamp" && "$(head -n1 "$stamp")" == "$inputs" && -f "$out/iso/$name" &&
      -f "$out/iso/$name.sha256" && ! -L "$out/iso/$name" && ! -L "$out/iso/$name.sha256" &&
      "$(tail -n +2 "$stamp")" == "$(cat "$out/iso/$name.sha256")" &&
      "$(cat "$out/iso/$name.sha256")" == "$(cd -- "$out/iso"; sha256sum "$name")" ]]; then
    printf 'Using %s/iso/%s\n' "$out" "$name"
    exit
fi

shopt -s nullglob
scratch="$(mktemp -d "$work/live-XXXXXXXX")"
trap 'printf "ISO build files: %s\n" "$scratch"' ERR
install -d "$scratch/root" "$scratch/cd/boot" "$scratch/cd/efi/boot"
kernel_args='root=live:LABEL=SILEN_LIVE rd.live.image rd.live.overlay.overlayfs=1 vt.default_utf8=1'
cp -a -- "$root/." "$scratch/root/"
for dir in boot root usr/bin usr/share/silen etc/xdg/fastfetch etc/systemd/system/getty.target.wants; do
    [[ "$(realpath -m -- "$scratch/root/$dir")" == "$scratch/root/$dir" ]] ||
        die "unexpected symlink in target path $dir"
done
pack_runtime() {
    local name="$1" version="$2" payload="$3" metadata="$4"
    local archive="$name-$version-1-x86_64.spk" key package stamp
    package="$out/packages/$archive"
    stamp="$out/cache/$archive.sha256"
    key="$( { hash_tree -C "$payload"; sha256sum < "$metadata"; } | sha256sum | cut -d' ' -f1)"
    if [[ -f "$package" && -f "$stamp" &&
          "$(cat "$stamp")" == "$(printf '%s\n' "$key"; sha256sum < "$package")" ]] &&
        "$out/work/spk" verify "$package"; then
        printf 'Using %s\n' "$archive"
    else
        (cd -- "$scratch"; "$out/work/spk" pack "$metadata" "$payload")
        "$out/work/spk" verify "$scratch/$archive"
        { printf '%s\n' "$key"; sha256sum < "$scratch/$archive"; } > "$scratch/$archive.sha256"
        mv -T -- "$scratch/$archive" "$package"
        mv -T -- "$scratch/$archive.sha256" "$stamp"
    fi
    "$out/work/spk" --root "$scratch/root" get "$package"
}

glibc_source="$out/work/bootstrap/sources/glibc-$glibc_version.tar.xz"
glibc_root="$scratch/glibc"
for path in usr/lib/ld-linux-x86-64.so.2 usr/lib/lib{c,m}.so.6 \
    usr/lib/lib{anl,BrokenLocale,mvec,nsl,rt,thread_db,util}.so.1 \
    usr/lib/lib{c_malloc_debug,pthread}.so.0 \
    usr/lib/lib{dl,resolv,nss_compat,nss_db,nss_dns,nss_files,nss_hesiod}.so.2 \
    usr/lib/{gconv,libmemusage.so,libpcprofile.so} usr/libexec/getconf usr/share/i18n \
    usr/bin/{gencat,getconf,getent,iconv,ldd,ldconfig,locale,localedef,makedb,mtrace,pldd,sotruss,sprof,zdump,zic}; do
    install -d "$glibc_root/${path%/*}"
    mv -T -- "$scratch/root/$path" "$glibc_root/$path"
done
install -d "$glibc_root/usr/share/licenses/glibc"
tar -xf "$glibc_source" --strip-components=1 -C "$glibc_root/usr/share/licenses/glibc" \
    "glibc-$glibc_version/COPYING.LIB" "glibc-$glibc_version/LICENSES"
cat > "$scratch/glibc.toml" <<META
name = "glibc"
version = "$glibc_version"
release = 1
architecture = "x86_64"
description = "GNU C library runtime"
license = "LGPL-2.1-or-later"
upstream_url = "https://www.gnu.org/software/libc/"
META
pack_runtime glibc "$glibc_version" "$glibc_root" "$scratch/glibc.toml"
locale_dir="$scratch/root/usr/lib/locale"
install -d "$locale_dir"
locale_key="$(sha256sum < "$out/packages/glibc-$glibc_version-1-x86_64.spk" | cut -d' ' -f1)"
locale_cache="$out/cache/C.utf8-$locale_key.tar"
if [[ -f "$locale_cache" && -f "$locale_cache.sha256" &&
      "$(cat "$locale_cache.sha256")" == "$(sha256sum < "$locale_cache")" ]]; then
    tar -xf "$locale_cache" -C "$locale_dir"
else
    podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        -v "$locale_dir:/usr/lib/locale:rw,z" --rootfs "$scratch/root:O" \
        /usr/bin/localedef --no-archive -i C -f UTF-8 /usr/lib/locale/C.utf8
    tar -cf "$scratch/locale.tar" -C "$locale_dir" C.utf8
    sha256sum < "$scratch/locale.tar" > "$scratch/locale.sha256"
    mv -T "$scratch/locale.tar" "$locale_cache"
    mv -T "$scratch/locale.sha256" "$locale_cache.sha256"
fi
printf '%s\n' 'LANG=C.UTF-8' > "$scratch/root/etc/locale.conf"
sed -i '/^session required pam_systemd.so/i session required pam_env.so envfile=/etc/locale.conf' \
    "$scratch/root/etc/pam.d/login"

    pack_base_library() {
        local name="$1" version="$2" soname="$3" extension="$4" license="$5" license_file="$6" url="$7"
        local payload="$scratch/$name" library="$scratch/root/usr/lib/$soname"
        [[ -e "$library" ]] || die "base library $soname is missing"
        install -d "$payload/usr/lib" "$payload/usr/share/licenses/$name"
        mv -- "$library" "$library".* "$payload/usr/lib/"
        tar -xOf "$out/work/bootstrap/sources/$name-$version.tar.$extension" "$name-$version/$license_file" \
            > "$payload/usr/share/licenses/$name/$license_file"
        cat > "$scratch/$name.toml" <<META
name = "$name"
version = "$version"
release = 1
architecture = "x86_64"
description = "$name runtime library"
license = "$license"
upstream_url = "$url"
depends = ["glibc"]
META
        pack_runtime "$name" "$version" "$payload" "$scratch/$name.toml"
    }
    pack_base_library zlib 1.3.1 libz.so.1 gz Zlib LICENSE https://zlib.net/
    pack_base_library libffi 3.8.3 libffi.so.8 gz MIT LICENSE https://sourceware.org/libffi/
    pack_base_library expat 2.11.0 libexpat.so.1 xz MIT COPYING https://libexpat.github.io/
plan_packages
# Base packages own the previously unmanaged bootstrap files.
for package in "${base_packages[@]}"; do
    list_package_files "$package" >> "$scratch/base-files"
done
python3 - "$scratch" <<'MIGRATE_BASE'
from pathlib import Path
import sys

stage = Path(sys.argv[1])
root = stage / "root"
for entry in (stage / "base-files").read_text().splitlines():
    if not entry.startswith("root/"):
        continue
    path = stage / entry
    if not (path.is_symlink() or path.is_file()):
        continue
    if path.parent.resolve() != path.parent or ".." in path.parts:
        raise SystemExit(f"unsafe base path {path}")
    backup = stage / "base-bootstrap-files" / path.relative_to(root)
    backup.parent.mkdir(parents=True, exist_ok=True)
    path.rename(backup)
MIGRATE_BASE
for package in "${base_packages[@]}"; do
    "$out/work/spk" --root "$scratch/root" get "$package"
done
for file in chage chfn chsh gpasswd newgidmap newgrp newuidmap passwd su; do
    chmod 4755 "$scratch/root/usr/bin/$file"
done
chmod 4755 "$scratch/root/usr/bin/sudo"

install -Dm755 "$out/work/spk" "$scratch/root/usr/bin/spk"
install -Dm644 "$project/config/fastfetch/config.jsonc" "$scratch/root/etc/xdg/fastfetch/config.jsonc"
install -Dm644 "$project/config/fastfetch/fastfetch.txt" "$scratch/root/usr/share/silen/fastfetch.txt"
install -d "$scratch/root/etc/systemd/system/getty.target.wants"
ln -sfn ../../../usr/lib/systemd/system/multi-user.target "$scratch/root/etc/systemd/system/default.target"
ln -sfn ../../../../usr/lib/systemd/system/getty@.service \
    "$scratch/root/etc/systemd/system/getty.target.wants/getty@tty1.service"
chmod 0700 "$scratch/root/root"
printf 'silen\n' > "$scratch/hostname"
printf 'Silen Linux\n\n' > "$scratch/issue"
install -m644 "$scratch/hostname" "$scratch/issue" "$scratch/root/etc/"
printf '127.0.0.1 localhost\n127.0.1.1 silen\n::1 localhost ip6-localhost ip6-loopback\n' > "$scratch/root/etc/hosts"
printf '%s\n' 'C /home/silen/.bashrc - silen silen - /etc/skel/.bashrc' \
    >> "$scratch/root/etc/tmpfiles.d/silen-home.conf"
live_password='$6$silen-live$SffMO8bL4lqWH6Z0KEd9gpFGPhsSDyWID5dWcUhovL0OzlthaPQbevEObjtMPPLS6mpYX2fHitCQsRs4Y9I1v.'
awk -F: -v OFS=: -v hash="$live_password" '$1 == "silen" {$2 = hash; $3 = ""; $5 = ""} {print}' \
    "$scratch/root/etc/shadow" > "$scratch/shadow"
install -m600 "$scratch/shadow" "$scratch/root/etc/shadow"
[[ -f "$scratch/root/usr/bin/sudo" && ! -L "$scratch/root/usr/bin/sudo" ]] ||
    die "the independent root does not contain sudo"
printf '%s\n' 'root ALL=(ALL) ALL' 'silen ALL=(ALL) NOPASSWD: ALL' > "$scratch/sudoers"
install -m440 "$scratch/sudoers" "$scratch/root/etc/sudoers"
chmod 4755 "$scratch/root/usr/bin/sudo"
for tool in halt poweroff reboot; do
    ln -sfn systemctl "$scratch/root/usr/bin/$tool"
done
base="$out/cache/live-base.tar"
base_key="$( {
    hash_tree --exclude=./usr/bin/spk -C "$scratch/root"
    sha256sum "${base_packages[@]}" "${common[@]}"
} | sha256sum | cut -d' ' -f1)"
if [[ -f "$base" && ! -L "$base" && -f "$base.sha256" && ! -L "$base.sha256" &&
      "$(head -n1 "$base.sha256")" == "$base_key" &&
      "$(tail -n +2 "$base.sha256")" == "$(sha256sum < "$base")" ]]; then
    printf 'Using verified shared live root\n'
    mv -T "$scratch/root" "$scratch/bootstrap"
    mkdir "$scratch/root"
    tar -xpf "$base" -C "$scratch/root"
    install -m755 "$out/work/spk" "$scratch/root/usr/bin/spk"
else
    # Move only bootstrap copies covered by pinned archives, inside the disposable staging root.
    for package in "${live_packages[@]}" "$kernel_headers"; do
        list_package_files "$package" >> "$scratch/live-files"
    done
    python3 - "$scratch" <<'MIGRATE'
from pathlib import Path
import sys

stage = Path(sys.argv[1])
root = stage / "root"
for entry in (stage / "live-files").read_text().splitlines():
    if not entry.startswith("root/usr/"):
        continue
    path = stage / entry
    if not (path.is_symlink() or path.is_file()):
        continue
    if path.parent.resolve() != path.parent or ".." in path.parts:
        raise SystemExit(f"unsafe bootstrap path {path}")
    backup = stage / "bootstrap-files" / path.relative_to(root)
    backup.parent.mkdir(parents=True, exist_ok=True)
    path.rename(backup)
MIGRATE
    for package in "${common[@]}"; do
        "$out/work/spk" --root "$scratch/root" get "$package"
    done
    tar --exclude=./usr/bin/spk -cf "$scratch/base.tar" -C "$scratch/root" .
    chmod 600 "$scratch/base.tar"
    { printf '%s\n' "$base_key"; sha256sum < "$scratch/base.tar"; } > "$scratch/base.sha256"
fi
install -Dm644 "$project/config/repository.toml" "$scratch/root/etc/spk/repository.toml"
stage_console_tools

completion_version=2.17.0
completion_sha256=dd9d825e496435fb3beba3ae7bea9f77e821e894667d07431d1d4c8c570b9e58
completion_source="$out/cache/bash-completion-$completion_version.tar.xz"
if [[ ! -f "$completion_source" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 \
        "https://github.com/scop/bash-completion/releases/download/$completion_version/${completion_source##*/}" \
        -o "$scratch/bash-completion.tar.xz"
    [[ "$(sha256sum < "$scratch/bash-completion.tar.xz")" == "$completion_sha256  -" ]] ||
        die "bash-completion source checksum failed"
    mv -T "$scratch/bash-completion.tar.xz" "$completion_source"
fi
[[ "$(sha256sum < "$completion_source")" == "$completion_sha256  -" ]] ||
    die "bash-completion source checksum failed"
mkdir "$scratch/completion-source" "$scratch/completion"
tar -xf "$completion_source" -C "$scratch/completion-source" --strip-components=1
(
    cd -- "$scratch/completion-source"
    ./configure --prefix=/usr --sysconfdir=/etc > "$scratch/bash-completion-configure.log"
    make -s DESTDIR="$scratch/completion" install
)
install -Dm644 "$scratch/completion-source/COPYING" "$scratch/completion/usr/share/licenses/bash-completion/COPYING"
cat > "$scratch/bash-completion.toml" <<META
name = "bash-completion"
version = "$completion_version"
release = 1
architecture = "x86_64"
description = "Programmable completion for Bash"
license = "GPL-2.0-or-later"
upstream_url = "https://github.com/scop/bash-completion"
depends = ["bash"]
META
pack_runtime bash-completion "$completion_version" "$scratch/completion" "$scratch/bash-completion.toml"
install -Dm644 "$project/config/bash/bash.bashrc" "$scratch/root/etc/bash.bashrc"

wallpapers="$scratch/wallpapers"
install -d "$wallpapers/usr/share/backgrounds/silen" "$wallpapers/usr/share/licenses/silen-wallpapers"
find "$project/wallpapers" -maxdepth 1 -type f ! -name LICENSE ! -name README.md -exec \
    install -m644 -t "$wallpapers/usr/share/backgrounds/silen" -- '{}' +
install -m644 "$project/wallpapers/"{LICENSE,README.md} "$wallpapers/usr/share/licenses/silen-wallpapers/"
cat > "$scratch/silen-wallpapers.toml" <<'META'
name = "silen-wallpapers"
version = "1.0"
release = 1
architecture = "x86_64"
description = "Silen Linux desktop wallpapers"
license = "CC-BY-4.0"
upstream_url = "https://github.com/SilenLinux/SilenLinux"
META
pack_runtime silen-wallpapers 1.0 "$wallpapers" "$scratch/silen-wallpapers.toml"

install -Dm644 "$project/config/flatpak/flathub.flatpakrepo" \
    "$scratch/root/usr/share/flatpak/remotes.d/flathub.flatpakrepo"
install -d "$scratch/root/var/lib/flatpak"
podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    -v "$scratch/root/var/lib/flatpak:/var/lib/flatpak:rw,z" --rootfs "$scratch/root:O" \
    /usr/bin/flatpak --system remotes --columns=name | grep -Fx flathub
install -Dm644 "$project/config/flatpak/tmpfiles.conf" "$scratch/root/usr/lib/tmpfiles.d/silen-flatpak.conf"
install -Dm644 "$project/config/flatpak/user-tmpfiles.conf" "$scratch/root/usr/share/user-tmpfiles.d/silen-flatpak.conf"
install -Dm644 "$project/config/flatpak/silen-flathub-user.service" \
    "$scratch/root/usr/lib/systemd/user/silen-flathub-user.service"
install -d "$scratch/root/usr/lib/systemd/user/default.target.wants"
ln -s ../silen-flathub-user.service \
    "$scratch/root/usr/lib/systemd/user/default.target.wants/silen-flathub-user.service"
install -Dm644 "$project/config/desktop-environment.conf" "$scratch/root/usr/lib/environment.d/60-silen-desktop.conf"
cursor="$scratch/root/usr/share/icons/default"
install -Dm644 "$project/config/cursor/index.theme" "$cursor/index.theme"
install -d "$cursor/cursors"
python3 "$project/iso/build-cursor.py" "$project/config/cursor/default.rgba" "$cursor/cursors/left_ptr"
ln -s left_ptr "$cursor/cursors/default"
ln -s left_ptr "$cursor/cursors/arrow"
install -Dm644 "$project/config/cursor/60_silen_cursor.gschema.override" \
    "$scratch/root/usr/share/glib-2.0/schemas/60_silen_cursor.gschema.override"
install -d "$scratch/root/etc/systemd/system/sockets.target.wants"
ln -s /usr/lib/systemd/system/polkit-agent-helper.socket \
    "$scratch/root/etc/systemd/system/sockets.target.wants/polkit-agent-helper.socket"
printf '%s\n' 'KEYMAP=@kernel' > "$scratch/root/etc/vconsole.conf"
install -d "$scratch/root/usr/share/silen"
tar -xOf "$glibc_source" "glibc-$glibc_version/localedata/SUPPORTED" |
    awk '{
        split($1, entry, "/")
        if (entry[2] != "UTF-8") next
        split(entry[1], modifier, "@")
        sub(/[.]UTF-8$/, "", modifier[1])
        id = modifier[1] ".UTF-8" (modifier[2] ? "@" modifier[2] : "")
        source = modifier[1] (modifier[2] ? "@" modifier[2] : "")
        if (id != "C.UTF-8" && !seen[id]++) print id "\t" source
    }' > "$scratch/root/usr/share/silen/installer-locales"
[[ -s "$scratch/root/usr/share/silen/installer-locales" ]] || die "installer locale list is empty"
install -Dm755 "$project/installer/install-system" "$scratch/root/usr/libexec/silen/install-system"
install -Dm755 "$installer_bin" "$scratch/root/usr/libexec/silen/silen-installer"
install -Dm755 "$project/installer/silen-installer-run" "$scratch/root/usr/libexec/silen/silen-installer-run"
install -Dm644 "$project/installer/silen-installer.desktop" "$scratch/root/usr/share/applications/silen-installer.desktop"
install -Dm644 "$project/installer/silen-installer-autostart.desktop" "$scratch/root/etc/xdg/autostart/silen-installer.desktop"
install -Dm644 "$project/installer/artwork/silen.svg" "$scratch/root/usr/share/icons/hicolor/scalable/apps/silen.svg"
install -Dm755 "$welcome_bin" "$scratch/root/usr/libexec/silen/silen-welcome"
install -Dm755 "$project/welcome/silen-welcome-run" "$scratch/root/usr/libexec/silen/silen-welcome-run"
install -Dm644 "$project/welcome/org.silenlinux.Welcome.desktop" "$scratch/root/usr/share/applications/org.silenlinux.Welcome.desktop"
install -Dm644 "$project/welcome/org.silenlinux.Welcome.autostart.desktop" "$scratch/root/etc/xdg/autostart/org.silenlinux.Welcome.desktop"
install -Dm644 "$project/welcome/artwork/org.silenlinux.Welcome.png" "$scratch/root/usr/share/icons/hicolor/96x96/apps/org.silenlinux.Welcome.png"
install -d "$scratch/root/usr/lib/silen/qt6"
cp -a "$out/work/qt6-runtime/lib" "$out/work/qt6-runtime/plugins" "$scratch/root/usr/lib/silen/qt6/"
install -d "$scratch/root/usr/share/licenses/silen-qt6"
cp -a "$out/work/qt6-runtime/licenses/." "$scratch/root/usr/share/licenses/silen-qt6/"
install -m644 "$project/iso/qt-runtime-notice.txt" "$scratch/root/usr/share/licenses/silen-qt6/README"
install -Dm755 "$greetd_bin" "$scratch/root/usr/bin/greetd"
install -Dm755 "$greeter_dir/cosmic-greeter" "$scratch/root/usr/bin/cosmic-greeter"
install -Dm755 "$greeter_dir/cosmic-greeter-daemon" "$scratch/root/usr/bin/cosmic-greeter-daemon"
install -Dm755 "$project/greeter/cosmic-greeter-start" "$scratch/root/usr/bin/cosmic-greeter-start"
install -Dm644 "$project/greeter/cosmic-greeter.toml" "$scratch/root/etc/greetd/cosmic-greeter.toml"
install -Dm644 "$project/greeter/cosmic-greeter.pam" "$scratch/root/etc/pam.d/cosmic-greeter"
install -Dm644 "$project/greeter/greetd-greeter.pam" "$scratch/root/etc/pam.d/greetd-greeter"
install -Dm644 "$project/greeter/cosmic-greeter.service" "$scratch/root/usr/lib/systemd/system/cosmic-greeter.service"
install -Dm644 "$project/greeter/cosmic-greeter-daemon.service" "$scratch/root/usr/lib/systemd/system/cosmic-greeter-daemon.service"
install -Dm644 "$project/greeter/cosmic-greeter.sysusers" "$scratch/root/usr/lib/sysusers.d/cosmic-greeter.conf"
install -Dm644 "$project/greeter/cosmic-greeter.tmpfiles" "$scratch/root/usr/lib/tmpfiles.d/cosmic-greeter.conf"
install -Dm644 "$project/greeter/com.system76.CosmicGreeter.conf" "$scratch/root/usr/share/dbus-1/system.d/com.system76.CosmicGreeter.conf"
ln -sfn /dev/null "$scratch/root/etc/systemd/system/cosmic-greeter.service"
ln -sfn /dev/null "$scratch/root/etc/systemd/system/cosmic-greeter-daemon.service"
favorites="$scratch/root/usr/local/share/cosmic/com.system76.CosmicAppList/v1/favorites"
install -d "${favorites%/*}"
cp "$scratch/root/usr/share/cosmic/com.system76.CosmicAppList/v1/favorites" "$favorites"
sed -i '$i\    "silen-installer",' "$favorites"
install -Dm644 "$project/config/mimeapps.list" "$scratch/root/etc/xdg/mimeapps.list"
printf '%s\n' "$profile" > "$scratch/root/usr/share/silen/live-profile"
for package in "${nvidia_packages[@]}"; do
    "$out/work/spk" --root "$scratch/root" get "$package"
done
if (("${#desktop_packages[@]}")); then
    for program in start-cosmic cosmic-session cosmic-comp cosmic-settings-daemon cosmic-panel \
        cosmic-notifications cosmic-bg cosmic-launcher pop-launcher cosmic-term cosmic-applet-network \
        cosmic-app-list cosmic-applets cosmic-app-library cosmic-workspaces cosmic-osd \
        cosmic-files cosmic-files-applet cosmic-settings cosmic-randr update-desktop-database cosmic-edit Xwayland \
        pipewire wireplumber wpctl pactl pw-play pw-record aplay arecord alsaucm getfacl; do
        [[ -x "$scratch/root/usr/bin/$program" ]] || die "desktop packages are missing $program"
    done
    for file in usr/lib/udev/rules.d/70-uaccess.rules usr/lib/udev/rules.d/73-seat-late.rules \
        usr/lib/systemd/user/sockets.target.wants/pipewire.socket \
        usr/lib/systemd/user/sockets.target.wants/pipewire-pulse.socket \
        usr/lib/systemd/user/pipewire.service.wants/wireplumber.service \
        usr/lib/spa-0.2/alsa/libspa-alsa.so usr/lib/alsa-lib/libasound_module_pcm_pipewire.so \
        usr/share/alsa/ucm2/ucm.conf usr/share/dbus-1/system-services/org.freedesktop.RealtimeKit1.service; do
        [[ -s "$scratch/root/$file" ]] || die "audio stack is missing $file"
    done
    grep -q 'RUN{builtin}+="uaccess"' "$scratch/root/usr/lib/udev/rules.d/73-seat-late.rules" ||
        die "systemd-udev needs active-seat ACL support"
    for id in $(grep -hoE 'com\.system76\.[A-Za-z0-9]+' "$scratch/root"/usr/share/cosmic/com.system76.CosmicPanel.{Panel,Dock}/v1/plugins_* | sort -u); do
        entry="$scratch/root/usr/share/applications/$id.desktop"
        [[ -s "$entry" ]] || die "missing COSMIC panel entry $id"
        program="$(awk -F'[= ]' '/^Exec=/ {print $2; exit}' "$entry")"
        [[ -n "$program" && -x "$scratch/root/usr/bin/$program" ]] || die "missing applet $program"
    done
    # COSMIC looks up the whole defaults directory through XDG_DATA_DIRS.
    panel=cosmic/com.system76.CosmicPanel.Panel
    defaults="$scratch/root/usr/local/share/$panel"
    install -d "$defaults"
    cp -a "$scratch/root/usr/share/$panel/v1" "$defaults/"
    wings="$defaults/v1/plugins_wings"
    if [[ ! -x "$scratch/root/usr/libexec/bluetooth/bluetoothd" && ! -x "$scratch/root/usr/lib/bluetooth/bluetoothd" ]]; then
        sed -i 's/"com.system76.CosmicAppletBluetooth", *//g' "$wings"
    fi
    if [[ ! -x "$scratch/root/usr/libexec/upowerd" ]]; then
        sed -i 's/"com.system76.CosmicAppletBattery", *//g' "$wings"
    fi
    XDG_DATA_DIRS="$scratch/root/usr/share" update-mime-database "$scratch/root/usr/share/mime"
    update-desktop-database "$scratch/root/usr/share/applications"
    podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        -v "$scratch/root/usr/share/glib-2.0/schemas:/usr/share/glib-2.0/schemas:rw,z" \
        -v "$scratch/root/usr/lib/gio/modules:/usr/lib/gio/modules:rw,z" --rootfs "$scratch/root:O" \
        /usr/bin/bash -ec 'glib-compile-schemas --strict /usr/share/glib-2.0/schemas
            gio-querymodules /usr/lib/gio/modules
            grep -q libgvfsdbus /usr/lib/gio/modules/giomodule.cache'
    # GVfs watches the user data directory before the first Trash folder exists.
    install -d "$scratch/root/usr/share/user-tmpfiles.d" "$scratch/root/etc/systemd/user/basic.target.wants"
    printf '%s\n' 'd %h/.local/share :0700 - - -' > "$scratch/root/usr/share/user-tmpfiles.d/silen-desktop.conf"
    ln -s /usr/lib/systemd/user/systemd-tmpfiles-setup.service \
        "$scratch/root/etc/systemd/user/basic.target.wants/systemd-tmpfiles-setup.service"
    # Without polkit, restrict NetworkManager calls on the system bus to root and the live user.
    policy="$scratch/root/usr/share/dbus-1/system.d/org.freedesktop.NetworkManager.conf"
    [[ $(grep -c '<policy context="default">' "$policy") == 1 ]] || die "unexpected NetworkManager policy"
    sed -i 's/<policy context="default">/<policy user="silen">/' "$policy"
    sed -i '/^\[main\]$/a auth-polkit=false' "$scratch/root/etc/NetworkManager/NetworkManager.conf"
    install -d "$scratch/root/etc/sysusers.d"
    printf 'render:x:989:silen\n' >> "$scratch/root/etc/group"
    printf 'SUBSYSTEM=="drm", KERNEL=="renderD*", GROUP="render", MODE="0660"\n' \
        > "$scratch/root/usr/lib/udev/rules.d/61-silen-render.rules"
    printf 'g silen-admin -\nm silen silen-admin\n' \
        > "$scratch/root/etc/sysusers.d/silen-live.conf"
    install -d "$scratch/root/etc/profile.d" "$scratch/root/etc/systemd/system/getty@tty1.service.d" \
        "$scratch/root/usr/libexec"
    cat > "$scratch/root/etc/systemd/system/getty@tty1.service.d/live-autologin.conf" <<'GETTY'
[Service]
ExecStart=
ExecStart=-/usr/libexec/silen-live-getty ${TERM}
GETTY
    cat > "$scratch/root/usr/libexec/silen-live-getty" <<'GETTY_SCRIPT'
#!/usr/bin/bash
if [[ ! -e /run/silen-live-tty1 ]] && mkdir -m 0700 /run/silen-live-tty1; then
    exec /usr/sbin/agetty --autologin silen --noreset --noclear - "$@"
fi
exec /usr/sbin/agetty --noreset --noclear - "$@"
GETTY_SCRIPT
    chmod 755 "$scratch/root/usr/libexec/silen-live-getty"
    cat > "$scratch/root/etc/profile.d/silen-cosmic.sh" <<'SESSION'
if [[ $- == *i* && $USER == silen && -z ${WAYLAND_DISPLAY:-} && $(tty) == /dev/tty1 ]]; then
    for attempt in {1..15}; do
        [[ -S $XDG_RUNTIME_DIR/bus && -n $(compgen -G '/dev/dri/card[0-9]*') ]] && break
        sleep 1
    done
    unset attempt
    if [[ ${XDG_SEAT:-} == seat0 && ${XDG_VTNR:-} == 1 && -S $XDG_RUNTIME_DIR/bus ]] &&
        compgen -G '/dev/dri/card[0-9]*' >/dev/null &&
        [[ $(loginctl show-session "$XDG_SESSION_ID" -p Active --value) == yes ]] &&
        busctl --user list --no-pager >/dev/null; then
        export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
        export LANG="${LANG:-C.UTF-8}"
        if XDG_SESSION_TYPE=wayland /usr/bin/start-cosmic --in-login-shell >>"$XDG_RUNTIME_DIR/cosmic.log" 2>&1; then
            exit
        fi
        printf 'COSMIC stopped. See %s/cosmic.log and journalctl -b -t cosmic-comp.\n' "$XDG_RUNTIME_DIR" >&2
    else
        printf 'COSMIC needs an active seat, a DRM device and a user bus. Check loginctl session-status.\n' >&2
    fi
fi
SESSION
fi
images=("$scratch/root/boot"/vmlinuz-*)
(("${#images[@]}" == 1)) || die "expected one installed kernel image"
install -m644 "${images[0]}" "$scratch/cd/boot/vmlinuz"
release="${images[0]##*/vmlinuz-}"
[[ -d "$scratch/root/usr/lib/modules/$release" ]] || die "modules for $release are missing"
dracut_args=(--force --no-hostonly --no-hostonly-cmdline --no-early-microcode --gzip --add dmsquash-live)
if (("${#nvidia_packages[@]}")); then
    install -d "$scratch/root/usr/lib/udev/rules.d"
    printf '%s\n' 'ACTION=="add", SUBSYSTEM=="module", KERNEL=="nvidia", RUN{builtin}+="kmod load nvidia_drm"' \
        > "$scratch/root/usr/lib/udev/rules.d/61-silen-nvidia-drm.rules"
    nvidia_initramfs_files='/usr/lib/modprobe.d/silen-nvidia.conf /usr/lib/udev/rules.d/61-silen-nvidia-drm.rules'
    printf '%s\n' 'options nvidia NVreg_DeviceFileGID=989 NVreg_DeviceFileMode=0660' \
        'options nvidia-drm modeset=1 fbdev=1' > "$scratch/root/usr/lib/modprobe.d/silen-nvidia-drm.conf"
    nvidia_initramfs_files+=' /usr/lib/modprobe.d/silen-nvidia-drm.conf'
    install -d "$scratch/root/usr/libexec" "$scratch/root/usr/lib/systemd/system"
    cat > "$scratch/root/usr/libexec/silen-nvidia-devices" <<'DEVICES'
#!/usr/bin/bash
set -euo pipefail
shopt -s nullglob
for pci in /sys/bus/pci/devices/*; do
    if [[ $(<"$pci/vendor") == 0x10de && $(<"$pci/class") == 0x03* ]]; then
        modprobe nvidia_drm
        break
    fi
done
gpus=(/proc/driver/nvidia/gpus/*/information)
(("${#gpus[@]}")) || exit 0
nvidia-modprobe -c 255 -m
for info in "${gpus[@]}"; do
    minor="$(awk '/^Device Minor:/ {print $NF}' "$info")"
    [[ "$minor" =~ ^[0-9]+$ ]] || { printf 'Missing minor in %s\n' "$info" >&2; exit 1; }
    nvidia-modprobe -c "$minor"
    test -c "/dev/nvidia$minor"
done
test -c /dev/nvidiactl
test -c /dev/nvidia-modeset

# The vendor UVM helper ignores NVreg_DeviceFileMode and creates both nodes as 0666.
modprobe nvidia_uvm
major="$(awk '$2 == "nvidia-uvm" {print $1}' /proc/devices)"
[[ "$major" =~ ^[0-9]+$ ]]
for minor in 0 1; do
    node=/dev/nvidia-uvm
    if ((minor)); then node+=-tools; fi
    [[ -c "$node" ]] || mknod -m 0660 "$node" c "$major" "$minor"
    chmod 0660 "$node"
    chgrp render "$node"
done
DEVICES
    chmod 755 "$scratch/root/usr/libexec/silen-nvidia-devices"
    cat > "$scratch/root/usr/lib/systemd/system/silen-nvidia-devices.service" <<'UNIT'
[Unit]
Description=Prepare NVIDIA device nodes
After=systemd-modules-load.service systemd-udev-trigger.service systemd-sysusers.service
Before=getty@tty1.service
[Service]
Type=oneshot
RemainAfterExit=yes
TimeoutStartSec=45
ExecStart=/usr/libexec/silen-nvidia-devices
[Install]
WantedBy=multi-user.target
UNIT
    install -d "$scratch/root/etc/systemd/system/multi-user.target.wants"
    ln -sfn ../../../../usr/lib/systemd/system/silen-nvidia-devices.service \
        "$scratch/root/etc/systemd/system/multi-user.target.wants/silen-nvidia-devices.service"
    dracut_args+=(--omit-drivers nouveau --add-drivers 'nvidia nvidia-modeset nvidia-drm nvidia-uvm'
        --install "$nvidia_initramfs_files")
    kernel_args+=' rd.driver.blacklist=nouveau modprobe.blacklist=nouveau'
fi
podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    -v "$scratch/root/usr/lib/modules:/usr/lib/modules:rw,z" --rootfs "$scratch/root:O" \
    /usr/bin/bash -s -- "$release" "$profile" "${#desktop_packages[@]}" <<'CHECK'
set -euo pipefail
release="$1"
test -s /usr/lib/locale/C.utf8/LC_CTYPE
test "$(LC_ALL=C.UTF-8 locale charmap)" = UTF-8
test -s /usr/share/terminfo/l/linux
test -s /usr/share/terminfo/x/xterm-256color
depmod "$release"
grep -i 'pci:v000010ECd0000C822.* rtw88_8822ce$' "/usr/lib/modules/$release/modules.alias"
for fw in rtw88/rtw8822c{,_wow}_fw.bin mt7662.bin mediatek/mt7927/WIFI_RAM_CODE_MT6639_2_1.bin \
        mediatek/WIFI_RAM_CODE_MT7961_1.bin \
        ath9k_htc/htc_9271-1.4.0.fw regulatory.db{,.p7s}; do
    test -s "/usr/lib/firmware/$fw" || { printf 'Missing firmware %s\n' "$fw" >&2; exit 1; }
done
(( $3 )) || exit 0
libraries=(/usr/bin/{cosmic-comp,cosmic-applet-network,cosmic-term,Xwayland,pop-launcher}
    /usr/bin/{cosmic-settings,cosmic-randr,update-desktop-database,cosmic-edit,cosmic-files,cosmic-osd,cosmic-workspaces,cosmic-app-library}
    /usr/libexec/{xdg-desktop-portal,xdg-desktop-portal-cosmic,gvfsd,gvfsd-trash}
    /usr/lib/lib{EGL,EGL_mesa,gbm,GLX,vulkan}.so.* /usr/lib/gbm/dri_gbm.so
    /usr/lib/dri/{iris,radeonsi,nouveau,virtio_gpu}_dri.so /usr/lib/libvulkan_{intel,radeon}.so)
if [[ "$2" == standard ]]; then
    test ! -e /usr/share/glvnd/egl_vendor.d/10_nvidia.json
    test ! -e /usr/lib/modprobe.d/silen-nvidia.conf
    test ! -e /usr/bin/nvidia-smi
else
    driver="$(modinfo -k "$release" -F version nvidia)"
    case "$2:$driver" in
        nvidia:610.*|nvidia-legacy:580.*) ;;
        *) printf 'Unexpected driver %s for %s\n' "$driver" "$2" >&2; exit 1 ;;
    esac
    for module in nvidia nvidia-modeset nvidia-drm nvidia-uvm; do
        [[ "$(modinfo -k "$release" -F vermagic "$module")" == "$release "* ]]
        [[ "$(modinfo -k "$release" -F version "$module")" == "$driver" ]]
        modprobe -S "$release" --show-depends "$module" >/dev/null
    done
    for parameter in modeset fbdev; do
        modinfo -k "$release" -F parm nvidia_drm | grep "^$parameter:"
    done
    for fw in $(modinfo -k "$release" -F firmware nvidia); do
        test -s "/usr/lib/firmware/$fw" || { printf 'Missing firmware %s\n' "$fw" >&2; exit 1; }
    done
    test "$(readlink /usr/lib/libEGL_nvidia.so.0)" = "libEGL_nvidia.so.$driver"
    test "$(readlink -f /usr/lib/gbm/nvidia-drm_gbm.so)" = "/usr/lib/libnvidia-allocator.so.$driver"
    libraries+=(/usr/lib/lib*vidia*.so.* /usr/lib/gbm/nvidia-drm_gbm.so /usr/bin/nvidia-{modprobe,smi})
fi
for file in "${libraries[@]}"; do
    /usr/lib/ld-linux-x86-64.so.2 --list "$file" >/dev/null
done
CHECK
initramfs_key="$( {
    hash_tree --exclude=./etc/xdg/fastfetch --exclude=./usr/share/silen \
        --exclude=./var/lib/spk --exclude=./usr/bin/spk -C "$scratch/root"
    printf '%s\n' "$release" "${dracut_args[@]}"
} | sha256sum | cut -d' ' -f1)"
cache="$out/cache/initramfs"
[[ "$(realpath -m -- "$cache")" == "$cache" ]] || die "unsafe initramfs cache path"
install -d "$cache"
initramfs="$cache/$initramfs_key.img"
if [[ -s "$initramfs" && -f "$initramfs.sha256" &&
      "$(cat "$initramfs.sha256")" == "$(sha256sum < "$initramfs")" ]]; then
    printf 'Using Dracut initramfs for %s\n' "$release"
    cp -- "$initramfs" "$scratch/cd/boot/initramfs.img"
else
    printf 'Building Dracut initramfs for %s\n' "$release"
    podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        --env DRACUT_NO_MKNOD=1 --entrypoint /usr/bin/dracut -v "$scratch/cd/boot:/output:Z" \
        --rootfs "$scratch/root:O" "${dracut_args[@]}" --kver "$release" /output/initramfs.img ||
        die "Dracut failed for $release"
    [[ -s "$scratch/cd/boot/initramfs.img" ]] || die "Dracut did not produce an initramfs"
    cp -- "$scratch/cd/boot/initramfs.img" "$scratch/initramfs.img"
    sha256sum < "$scratch/initramfs.img" > "$scratch/initramfs.sha256"
    mv -T -- "$scratch/initramfs.img" "$initramfs"
    mv -T -- "$scratch/initramfs.sha256" "$initramfs.sha256"
fi
cat > "$scratch/grub.cfg" <<GRUB
serial --unit=0 --speed=115200
terminal_output console serial
set timeout=1
menuentry 'Silen Linux' {
    search --no-floppy --label SILEN_LIVE --set=root
    linux /boot/vmlinuz console=tty0 console=ttyS0,115200 $kernel_args
    initrd /boot/initramfs.img
}
GRUB

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:Z" -w "/work/${scratch##*/}" \
    "$image" bash -s -- "$jobs" "$name" "$profile" <<'BUILD'
set -euo pipefail
gzip -dc cd/boot/initramfs.img | cpio -it --quiet > initramfs.list
if [[ "$3" != standard ]]; then
    for file in root/usr/lib/modules/*/updates/nvidia/nvidia{,-modeset,-drm,-uvm}.ko \
            root/usr/lib/firmware/nvidia/[0-9]*/*.bin root/usr/lib/modprobe.d/silen-nvidia*.conf \
            root/usr/lib/udev/rules.d/61-silen-nvidia-drm.rules; do
        grep -Fxq "${file#root/}" initramfs.list ||
            { printf 'Missing initramfs file %s\n' "$file" >&2; exit 1; }
    done
    if grep '/nouveau.ko$' initramfs.list; then exit 1; fi
fi
mkdir -p cd/LiveOS
mksquashfs root cd/LiveOS/squashfs.img -noappend -all-root -xattrs-exclude '^security[.]selinux$' -comp zstd -processors "$1"
sha256sum < cd/LiveOS/squashfs.img > cd/LiveOS/squashfs.sha256
install -Dm755 /work/grub/bin/grub-mkstandalone cd/installer/grub/bin/grub-mkstandalone
mkdir -p cd/installer/grub/lib/grub
cp -a /work/grub/lib/grub/x86_64-efi cd/installer/grub/lib/grub/
/work/grub/bin/grub-mkstandalone --directory=/work/grub/lib/grub/x86_64-efi --format=x86_64-efi \
    --fonts='' --locales='' --modules='part_gpt part_msdos iso9660 search search_label serial linux normal' \
    --output=cd/efi/boot/bootx64.efi "boot/grub/grub.cfg=grub.cfg"
truncate -s 16M cd/efi.img
mformat -i cd/efi.img ::
mmd -i cd/efi.img ::/efi ::/efi/boot
mcopy -i cd/efi.img cd/efi/boot/bootx64.efi ::/efi/boot/bootx64.efi
name="$2"
xorriso -as mkisofs -V SILEN_LIVE -e efi.img -no-emul-boot -append_partition 2 0xef cd/efi.img -o "$name" cd
sha256sum "$name" > "$name.sha256"
BUILD

{ printf '%s\n' "$inputs"; cat "$scratch/$name.sha256"; } > "$scratch/inputs"
if [[ -f "$scratch/base.tar" ]]; then
    mv -T "$scratch/base.tar" "$base"
    mv -T "$scratch/base.sha256" "$base.sha256"
fi
mv -T -- "$scratch/$name" "$out/iso/$name"
mv -T -- "$scratch/$name.sha256" "$out/iso/$name.sha256"
mv -T -- "$scratch/inputs" "$stamp"
rm -rf -- "$scratch"
printf 'ISO assembled at %s/iso/%s\n' "$out" "$name"
