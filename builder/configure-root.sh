#!/usr/bin/bash
# Executed in the installroot by compose.sh.
set -Eeuo pipefail
[[ -f /run/silen-compose-root && ! -e /sys/firmware/efi && ! -e /run/systemd/system ]] || {
    echo 'This script requires the private Silen compose root.' >&2
    exit 1
}
trap 'echo "Live-root setup failed at line $LINENO: $BASH_COMMAND" >&2' ERR
export LC_ALL=C.UTF-8
echo 'LANG=en_US.UTF-8' > /etc/locale.conf
ln -sfn ../usr/share/zoneinfo/UTC /etc/localtime
ln -sfn ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
version_id=$(sed -n 's/^VERSION_ID=//p' /usr/lib/os-release | head -n1)
support_end=$(sed -n 's/^SUPPORT_END=//p' /usr/lib/os-release | head -n1)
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
} > /etc/os-release.silen
mv -Tf /etc/os-release.silen /etc/os-release
printf '45\n' > /etc/dnf/vars/releasever
authselect select local --force --nobackup
# Public live-only password; root login remains locked.
useradd --create-home --groups wheel --shell /bin/bash --password \
    '$6$SilenLive$juHMAX8mGlpMDl5VkF2ypL9wHnjSNy8KiZDTZvVnlglp0mL1lzEF2lFYEZ5SMfRaGWF/d9i0cNO9pa7UID1Hm0' silen
passwd -l root
systemctl enable NetworkManager.service systemd-resolved.service sddm.service bluetooth.service
systemctl set-default graphical.target
systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service
: > /etc/machine-id
if [[ -f /var/lib/systemd/random-seed ]]; then unlink /var/lib/systemd/random-seed; fi
kernels=(/usr/lib/modules/*/vmlinuz)
[[ ${#kernels[@]} == 1 && -f ${kernels[0]} ]]
kver=$(basename "$(dirname "${kernels[0]}")")
depmod "$kver"
# The compose namespace has no syslog daemon. Log to the build transcript.
printf 'sysloglvl=0\nstdloglvl=4\n' > /etc/dracut.conf.d/99-compose-log.conf
DRACUT_NO_MKNOD=1 dracut --no-hostonly --no-hostonly-cmdline --reproducible --force /run/live-initrd.img "$kver"
unlink /etc/dracut.conf.d/99-compose-log.conf
lsinitrd /run/live-initrd.img > /run/initrd-files.txt
for member in themes/silen/splash.png themes/silen/silen.script plymouth/script.so plymouth/label-freetype.so fonts/Plymouth.ttf /dmsquash-live-root; do
    grep -Fq "$member" /run/initrd-files.txt || { echo "Missing initramfs member: $member"; exit 1; }
done
