#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
work="$out/work/iso"
root="$out/rootfs"
image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
jobs="${JOBS:-$(nproc)}"
die() { printf 'iso: %s\n' "$*" >&2; exit 1; }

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
read -r glibc_version < "$out/work/bootstrap/glibc-version" || die "missing glibc build version"
[[ "$glibc_version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || die "invalid glibc version"
[[ -f "$out/work/kernel/selected" ]] || die "no kernel selected by the build controller"
read -r version revision < "$out/work/kernel/selected"
revision="${revision:-1}"
[[ "$version" =~ ^[1-9][0-9]*\.[0-9]+(\.[0-9]+)?$ && "$revision" =~ ^[1-9][0-9]*$ ]] ||
    die "invalid kernel package selection"
kernel="$out/packages/linux-$version-$revision-x86_64.spk"
[[ -f "$kernel" ]] || die "kernel package $kernel is missing"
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
desktop_packages=()
if [[ -f "$desktop" ]]; then
    [[ "$(realpath -m -- "$desktop")" == "$desktop" ]] || die "unsafe desktop package list path"
    while IFS= read -r archive || [[ -n "$archive" ]]; do
        [[ -z "$archive" ]] && continue
        [[ "$archive" =~ ^[a-z0-9][a-z0-9+_.-]+-x86_64\.spk$ ]] || die "invalid desktop package entry $archive"
        [[ -f "$out/packages/$archive" && ! -L "$out/packages/$archive" ]] ||
            die "desktop package $archive is missing"
        desktop_packages+=("$out/packages/$archive")
    done < "$desktop"
    (("${#desktop_packages[@]}")) || die "desktop package list is empty"
fi
nvidia_packages=()
if [[ "$profile" != standard ]]; then
    (("${#desktop_packages[@]}")) || die "build the shared COSMIC packages before the $profile image"
    userspace="$("$project/bootstrap/nvidia.sh" "$profile" filename)"
    module="$("$project/bootstrap/nvidia.sh" "$profile" modules-filename "$version" "$revision")"
    "$project/bootstrap/nvidia.sh" "$profile"
    "$project/bootstrap/nvidia.sh" "$profile" modules "$version" "$revision"
    nvidia_packages+=("$module" "$userspace")
fi
log="$(mktemp "$out/logs/iso-XXXXXXXX.log")"
printf 'ISO build log: %s\n' "$log"
exec > >(tee -a "$log") 2>&1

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
stamp="$work/$name.inputs"
hash_tree() {
    tar --sort=name --format=gnu --mtime=@0 --owner=0 --group=0 --numeric-owner "$@" -cf - . |
        sha256sum | cut -d' ' -f1
}
inputs="$( {
    hash_tree -C "$root"
    sha256sum "$kernel" "$wifi_firmware" "$graphics_firmware" "${desktop_packages[@]}" "${nvidia_packages[@]}" \
        "$out/work/spk" "$project/iso/build.sh" "$project/config/fastfetch/"*
    sha256sum "$out/work/bootstrap/glibc-version"
    hash_tree -C "$work/grub"
    podman image inspect --format '{{.Id}}' "$image"
} | sha256sum | cut -d' ' -f1)"
if [[ -f "$stamp" && "$(cat "$stamp")" == "$inputs" && -f "$out/iso/$name" &&
      -f "$out/iso/$name.sha256" &&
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
install -d "$scratch/root/usr/lib/locale"
podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    -v "$scratch/root/usr/lib/locale:/usr/lib/locale:rw,z" --rootfs "$scratch/root:O" \
    /usr/bin/bash -ec 'localedef --no-archive -i C -f UTF-8 /usr/lib/locale/C.utf8; test -s /usr/lib/locale/C.utf8/LC_CTYPE; test "$(LC_ALL=C.UTF-8 locale charmap)" = UTF-8'
printf '%s\n' 'LANG=C.UTF-8' > "$scratch/root/etc/locale.conf"

if (("${#desktop_packages[@]}")); then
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
fi
for package in "$kernel" "$wifi_firmware" "$graphics_firmware" \
        "${desktop_packages[@]}" "${nvidia_packages[@]}"; do
    "$out/work/spk" --root "$scratch/root" get "$package"
done
if (("${#desktop_packages[@]}")); then
    for program in start-cosmic cosmic-session cosmic-comp cosmic-settings-daemon cosmic-panel \
        cosmic-notifications cosmic-bg cosmic-launcher cosmic-term Xwayland pipewire wpctl; do
        [[ -x "$scratch/root/usr/bin/$program" ]] || die "desktop packages are missing $program"
    done
    install -d "$scratch/root/etc/sysusers.d"
    printf 'm silen audio\n' > "$scratch/root/etc/sysusers.d/silen-audio.conf"
    install -d "$scratch/root/etc/profile.d"
    if [[ ! -e "$scratch/root/etc/profile" ]]; then
        cat > "$scratch/root/etc/profile" <<'PROFILE'
for profile in /etc/profile.d/*.sh; do
    [ ! -r "$profile" ] || . "$profile"
done
unset profile
PROFILE
    fi
    cat > "$scratch/root/etc/profile.d/silen-cosmic.sh" <<'SESSION'
if [ "${USER:-}" = silen ] && [ -z "${WAYLAND_DISPLAY:-}" ] &&
   [ -t 0 ] && [ "$(tty)" = /dev/tty1 ]; then
    export XDG_SESSION_TYPE=wayland
    exec /usr/bin/start-cosmic --in-login-shell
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
    printf 'options nvidia-drm modeset=1 fbdev=1\n' > "$scratch/root/usr/lib/modprobe.d/silen-nvidia-drm.conf"
    nvidia_initramfs_files+=' /usr/lib/modprobe.d/silen-nvidia-drm.conf'
    install -d "$scratch/root/usr/libexec" "$scratch/root/usr/lib/systemd/system"
    cat > "$scratch/root/usr/libexec/silen-nvidia-devices" <<'DEVICES'
#!/usr/bin/bash
set -euo pipefail
shopt -s nullglob
gpus=(/proc/driver/nvidia/gpus/*/information)
((${#gpus[@]})) || exit 0
for info in "${gpus[@]}"; do
    minor="$(awk '/^Device Minor:/ {print $NF}' "$info")"
    [[ "$minor" =~ ^[0-9]+$ ]] || continue
    /usr/bin/nvidia-modprobe -c "$minor"
done
/usr/bin/nvidia-modprobe -m
DEVICES
    chmod 755 "$scratch/root/usr/libexec/silen-nvidia-devices"
    cat > "$scratch/root/usr/lib/systemd/system/silen-nvidia-devices.service" <<'UNIT'
[Unit]
Description=Prepare NVIDIA device nodes
After=systemd-modules-load.service systemd-udev-trigger.service
Before=getty@tty1.service
[Service]
Type=oneshot
ExecStart=/usr/libexec/silen-nvidia-devices
[Install]
WantedBy=multi-user.target
UNIT
    install -d "$scratch/root/etc/systemd/system/multi-user.target.wants"
    ln -sfn ../../../../usr/lib/systemd/system/silen-nvidia-devices.service \
        "$scratch/root/etc/systemd/system/multi-user.target.wants/silen-nvidia-devices.service"
    for module in nvidia nvidia-modeset nvidia-drm nvidia-uvm; do
        [[ -f "$scratch/root/usr/lib/modules/$release/updates/nvidia/$module.ko" ]] ||
            die "NVIDIA package is missing $module for $release"
    done
    podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        -v "$scratch/root/usr/lib/modules:/usr/lib/modules:rw,z" --rootfs "$scratch/root:O" \
        /usr/bin/bash -s -- "$release" <<'DEPMOD'
set -euo pipefail
for module in nvidia nvidia-modeset nvidia-drm nvidia-uvm; do
    [[ "$(modinfo -F vermagic "/usr/lib/modules/$1/updates/nvidia/$module.ko")" == "$1 "* ]] ||
        { printf 'Wrong kernel release for %s\n' "$module" >&2; exit 1; }
done
depmod "$1"
DEPMOD
    dracut_args+=(--omit-drivers nouveau --force-drivers 'nvidia nvidia-modeset nvidia-drm' --add-drivers nvidia-uvm
        --install "$nvidia_initramfs_files")
    kernel_args+=' rd.driver.blacklist=nouveau modprobe.blacklist=nouveau nvidia_drm.modeset=1 nvidia_drm.fbdev=1'
fi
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
    "$image" bash -s -- "$jobs" "$name" <<'BUILD'
set -euo pipefail
mkdir -p cd/LiveOS
mksquashfs root cd/LiveOS/squashfs.img -noappend -all-root -no-xattrs -comp zstd -processors "$1"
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

printf '%s\n' "$inputs" > "$scratch/inputs"
mv -T -- "$scratch/$name" "$out/iso/$name"
mv -T -- "$scratch/$name.sha256" "$out/iso/$name.sha256"
mv -T -- "$scratch/inputs" "$stamp"
rm -rf -- "$scratch"
printf 'ISO assembled at %s/iso/%s\n' "$out" "$name"
