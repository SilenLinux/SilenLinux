#!/usr/bin/bash
# Private offline bubblewrap namespace. /work is the only writable host bind.
set -euo pipefail
[[ $PWD == /work && -f /src/builder/compose.sh && ! -e /sys/firmware/efi ]]
root=/work/root
images=/work/iso/images
mkdir -p "$images" /work/iso/LiveOS /work/export
case "$1" in
install)
    mkdir -p /empty-repos "$root/etc/kernel/install.d" "$root/etc/dnf/vars"
    # We build a single generic live initrd explicitly after theming.
    ln -s /dev/null "$root/etc/kernel/install.d/50-dracut.install"
    rpmkeys --root "$root" --import /usr/share/pki/rpm-gpg/RPM-GPG-KEY-fedora-45-primary
    echo 'Installing verified Fedora release packages'
    mapfile -t fedora < <(awk '{print "/fedora/" $2}' /src/builder/config/fedora45.sha256)
    dnf5 -y --installroot="$root" --releasever=45 --setopt=reposdir=/empty-repos \
        --setopt=logdir=/run/compose-logs --setopt=transaction_history_dir=/run/compose-history \
        --setopt=install_weak_deps=False --setopt=localpkg_gpgcheck=True \
        install "${fedora[@]}"
    # Only the locally built packages use digest-only RPM verification.
    mapfile -t local_rpms < /work/local-rpms.txt
    rpm --root "$root" --define '_pkgverify_level digest' -Uvh "${local_rpms[@]}"
    cp -R /src/system/config/. "$root/"
    chmod -R u+rwX "$root/etc/skel"
    install -Dm644 /src/desktop/instantwm/config.toml "$root/etc/skel/.config/instantwm/config.toml"
    install -Dm755 /src/desktop/instantwm/silen-instantwm "$root/usr/bin/silen-instantwm"
    install -Dm644 /src/desktop/instantwm/silen-instantwm.desktop "$root/usr/share/wayland-sessions/silen-instantwm.desktop"
    install -Dm644 /src/branding/fastfetch.txt "$root/usr/share/silen/fastfetch.txt"
    install -d "$root/usr/share/plymouth/themes/silen"
    install -m644 /src/branding/plymouth/{silen.plymouth,silen.script,splash.png} "$root/usr/share/plymouth/themes/silen/"
    wallpaper_dir="$root/usr/share/backgrounds/silen"
    install -d "$wallpaper_dir"
    install -m644 /src/branding/wallpapers/*.png "$wallpaper_dir/"
    install -d "$root/usr/share/sddm/themes/silen"
    cp -a /src/branding/sddm/. "$root/usr/share/sddm/themes/silen/"
    # Build the persistent defaults from explicitly selected source files.
    target="$root/usr/share/silen/install"
    defaults="$target/root"
    mkdir -p "$target/rpms" "$defaults/etc"
    install -m644 /src/builder/config/{target.sha256,packages.conf} "$target/"
    for pkg in "${local_rpms[@]}"; do
        [[ ${pkg##*/} != silen-installer-* ]] && cp "$pkg" "$target/rpms/"
    done
    for path in etc/skel etc/sddm.conf.d etc/xdg/user-dirs.defaults etc/systemd/user/xdg-user-dirs.service.d etc/xdg/xdg-desktop-portal etc/plymouth/plymouthd.conf usr/bin/silen-instantwm usr/share/wayland-sessions/silen-instantwm.desktop usr/share/silen/fastfetch.txt usr/share/plymouth/themes/silen usr/share/sddm/themes/silen usr/share/backgrounds/silen; do
        (cd "$root" && cp -a --parents "$path" "$defaults/")
    done
    if [[ -d /src/system/target ]]; then cp -a /src/system/target/. "$defaults/"; fi
    version_id=$(sed -n 's/^VERSION_ID=//p' "$root/usr/lib/os-release" | head -n1)
    support_end=$(sed -n 's/^SUPPORT_END=//p' "$root/usr/lib/os-release" | head -n1)
    {
        printf 'NAME="Silen Linux"\n'
        printf 'VERSION="1.0 (First Light)"\n'
        printf 'ID=silen\n'
        printf 'ID_LIKE=fedora\n'
        printf 'VERSION_ID=%s\n' "${version_id:-45}"
        printf 'PRETTY_NAME="Silen Linux 1.0 (First Light)"\n'
        printf 'ANSI_COLOR="0;38;2;60;110;180"\n'
        printf 'DEFAULT_HOSTNAME=silen\n'
        printf 'LOGO=silen\n'
        if [[ -n $support_end ]]; then printf 'SUPPORT_END=%s\n' "$support_end"; fi
    } > "$defaults/etc/os-release"
    install -Dm644 "$defaults/etc/os-release" "$defaults/usr/share/silen/os-release"
    install -Dm644 "$defaults/etc/os-release" "$defaults/usr/lib/os-release"
    install -Dm644 /src/system/config/etc/motd "$defaults/etc/motd"
    cp -R --no-preserve=ownership /src/live/config/. "$root/"
    sed -i '/^exec_once = /s/]$/, "silen-installer"]/' "$root/etc/skel/.config/instantwm/config.toml"
    cat >> "$root/etc/skel/.config/instantwm/config.toml" <<'EOF'

[[rules]]
class = "silen-installer"
is_floating = "float_center"
EOF
    touch "$root/run/silen-compose-root"
    chroot "$root" /bin/bash -s < /src/builder/configure-root.sh
    cp "$root"/usr/lib/modules/*/vmlinuz "$images/vmlinuz"
    mv "$root/run/live-initrd.img" "$images/initrd.img"
    mv "$root/run/initrd-files.txt" /work/export/
    rpm --root "$root" -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' | sort > /work/export/packages.txt
    ;;
image)
    # The invoking user creates these mountpoints before the privileged namespace starts.
    chown 0:0 "$root" "$root"/{dev,proc,sys,run}
    unlink "$root/etc/kernel/install.d/50-dracut.install"
    # ldconfig's optional incremental cache records build-host inode numbers.
    # The runtime dynamic linker uses /etc/ld.so.cache, which is retained.
    if [[ -f $root/var/cache/ldconfig/aux-cache ]]; then unlink "$root/var/cache/ldconfig/aux-cache"; fi
    echo 'Packing the read-only live root with Fedora SELinux file contexts'
    # Read the guest's text contexts with the host PCRE version.
    mkdir /work/contexts
    for contexts in "$root"/etc/selinux/targeted/contexts/files/file_contexts*; do
        [[ $contexts == *.bin ]] || cp "$contexts" /work/contexts/
    done
    mkfs.erofs --quiet -U 9fd9ec69-2e74-52b3-abf4-a4c27cc7ed8b -zzstd,level=6 -C65536 -T "$SOURCE_DATE_EPOCH" \
        --file-contexts=/work/contexts/file_contexts \
        /work/iso/LiveOS/rootfs.erofs "$root"
    cp /src/builder/config/grub.cfg /work/grub.cfg
    grub2-script-check /work/grub.cfg
    grub2-mkstandalone -O x86_64-efi --locales='' --fonts='' \
        --modules='part_gpt fat iso9660 search search_label linux normal all_video' \
        -o /work/BOOTX64.EFI 'boot/grub/grub.cfg=/work/grub.cfg'
    install -Dm644 /work/BOOTX64.EFI /work/iso/EFI/BOOT/BOOTX64.EFI
    # mtools operates on this new regular file without a mount or loop device.
    truncate -s 16M /work/esp.img
    mformat -i /work/esp.img -N 0x53494c45 -v SILEN_EFI ::
    mmd -i /work/esp.img ::/EFI ::/EFI/BOOT
    mcopy -i /work/esp.img /work/BOOTX64.EFI ::/EFI/BOOT/BOOTX64.EFI
    xorriso -as mkisofs -R -J -V SILEN_LIVE -A 'Silen Linux 1.0 (First Light)' \
        --set_all_file_dates "$(date -u -d "@$SOURCE_DATE_EPOCH" +%Y%m%d%H%M%S00)" \
        -append_partition 2 0xef /work/esp.img -appended_part_as_gpt \
        -e '--interval:appended_partition_2:all::' -no-emul-boot \
        -o /work/export/Silen-Linux-1.0-x86_64.iso /work/iso
    cd /work/export
    sha256sum Silen-Linux-1.0-x86_64.iso > SHA256SUMS
    ;;
*) exit 2 ;;
esac
