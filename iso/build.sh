#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
work="$out/work/iso"
root="$out/rootfs"
image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
jobs="${JOBS:-$(nproc)}"
die() { printf 'iso: %s\n' "$*" >&2; exit 1; }

[[ "${1:-standard}" == standard ]] || die "graphics packages for $1 are pending"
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
for dir in "$work" "$work/sources" "$out/logs" "$out/iso"; do
    [[ "$(realpath -m -- "$dir")" == "$dir" ]] || die "unsafe directory $dir"
    mkdir -p -- "$dir"
done
exec 9>"$work/lock"
flock 9
[[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] || die "rootless Podman is required"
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
name=silen-linux-x86_64.iso
stamp="$work/$name.inputs"
hash_tree() {
    tar --sort=name --format=gnu --mtime=@0 --owner=0 --group=0 --numeric-owner "$@" -cf - . |
        sha256sum | cut -d' ' -f1
}
inputs="$( {
    hash_tree -C "$root"
    sha256sum "$kernel" "$wifi_firmware" "$graphics_firmware" "$out/work/spk" "$project/iso/build.sh" "$project/config/fastfetch/"*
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
kernel_args='root=live:LABEL=SILEN_LIVE rd.live.image rd.live.overlay.overlayfs=1'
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

glibc_archive="glibc-$glibc_version-1-x86_64.spk"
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
glibc_stamp="$out/cache/$glibc_archive.sha256"
glibc_package="$out/packages/$glibc_archive"
glibc_key="$( { hash_tree -C "$glibc_root"; sha256sum < "$scratch/glibc.toml"; } | sha256sum | cut -d' ' -f1)"
if [[ -f "$glibc_package" && -f "$glibc_stamp" &&
      "$(cat "$glibc_stamp")" == "$(printf '%s\n' "$glibc_key"; sha256sum < "$glibc_package")" ]] &&
    "$out/work/spk" verify "$glibc_package"; then
    printf 'Using %s\n' "$glibc_archive"
else
    (cd -- "$scratch"; "$out/work/spk" pack glibc.toml glibc)
    "$out/work/spk" verify "$scratch/$glibc_archive"
    { printf '%s\n' "$glibc_key"; sha256sum < "$scratch/$glibc_archive"; } > "$scratch/glibc.sha256"
    mv -T -- "$scratch/$glibc_archive" "$glibc_package"
    mv -T -- "$scratch/glibc.sha256" "$glibc_stamp"
fi
for package in "$glibc_package" "$kernel" "$wifi_firmware" "$graphics_firmware"; do
    "$out/work/spk" --root "$scratch/root" get "$package"
done
images=("$scratch/root/boot"/vmlinuz-*)
(("${#images[@]}" == 1)) || die "expected one installed kernel image"
install -m644 "${images[0]}" "$scratch/cd/boot/vmlinuz"
release="${images[0]##*/vmlinuz-}"
[[ -d "$scratch/root/usr/lib/modules/$release" ]] || die "modules for $release are missing"
dracut_args=(--force --no-hostonly --no-hostonly-cmdline --no-early-microcode --gzip --add dmsquash-live)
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
    "$image" bash -s -- "$jobs" <<'BUILD'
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
name=silen-linux-x86_64.iso
xorriso -as mkisofs -V SILEN_LIVE -e efi.img -no-emul-boot -append_partition 2 0xef cd/efi.img -o "$name" cd
sha256sum "$name" > "$name.sha256"
BUILD

printf '%s\n' "$inputs" > "$scratch/inputs"
mv -T -- "$scratch/$name" "$out/iso/$name"
mv -T -- "$scratch/$name.sha256" "$out/iso/$name.sha256"
mv -T -- "$scratch/inputs" "$stamp"
rm -rf -- "$scratch"
printf 'ISO assembled at %s/iso/%s\n' "$out" "$name"
