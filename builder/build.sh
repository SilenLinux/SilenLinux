#!/usr/bin/bash
set -Eeuo pipefail
cd "$(dirname "$(realpath "$0")")"
builder=$PWD
project=$(dirname "$builder")
[[ $(uname -m) == x86_64 && $(rpm -E '%fedora') == 45 ]] || { echo 'Fedora 45 x86_64 required'; exit 1; }
(( EUID != 0 )) || { echo 'Run as the build user. The isolated compose invokes sudo.'; exit 1; }
mkdir -p output cache
exec 9>cache/compose.lock
flock -n 9 || { echo 'Another compose is running'; exit 1; }
run=$(date -u +%Y%m%dT%H%M%SZ)-$$
exec > >(tee "output/$run.log") 2>&1
echo "Silen compose $run"
start=$SECONDS
for tool in bwrap dnf5 rpmkeys rpmbuild curl mkfs.erofs grub2-mkstandalone mformat xorriso; do
    command -v "$tool" >/dev/null || { echo "Missing $tool"; exit 1; }
done
prebuilt=$project/packages/prebuilt
instantwm_rpm=$(rpmspec -q --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}.rpm\n' "$project/packages/instantwm.spec")
read -r instantwm_sha256 locked_rpm < "$prebuilt/instantwm.sha256"
if [[ $locked_rpm != "$instantwm_rpm" ]]; then
    echo "Update packages/prebuilt with $instantwm_rpm and its checksum before composing." >&2
    exit 1
fi
(cd "$prebuilt" && printf '%s  %s\n' "$instantwm_sha256" "$instantwm_rpm" | sha256sum --strict -c -)
echo "Using prebuilt $instantwm_rpm"
lock=$builder/config/fedora45.sha256
if ! (cd cache/fedora45 && sha256sum --quiet -c "$lock"); then
    ./fetch-fedora.sh
    (cd cache/fedora45 && sha256sum --quiet -c "$lock")
fi
./package-desktop.sh
work=$(mktemp -d "$builder/.work-compose-XXXXXX")
mkdir -p "$work/export" "$work/root"/{dev,proc,sys,run}
# Capabilities apply only inside a private namespace. No physical device,
# host boot tree, EFI variable filesystem or host service socket is passed in.
box=(sudo bwrap --unshare-pid --unshare-net --unshare-uts --unshare-ipc --die-with-parent
    --clearenv --setenv PATH /usr/bin:/usr/sbin --setenv HOME /root --setenv LC_ALL C.UTF-8
    --setenv SYSTEMD_OFFLINE 1 --setenv SOURCE_DATE_EPOCH 1795737600
    --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/sbin /sbin
    --symlink usr/lib /lib --symlink usr/lib64 /lib64 --dir /etc
    --ro-bind /etc/crypto-policies /etc/crypto-policies --ro-bind /etc/alternatives /etc/alternatives
    --tmpfs /var --tmpfs /run --tmpfs /tmp --dir /root --dir /sys --dev /dev --proc /proc
    --bind "$work" /work --chdir /work --cap-drop ALL)
for cap in CHOWN DAC_OVERRIDE FOWNER FSETID SETFCAP SETGID SETUID SYS_CHROOT; do box+=(--cap-add "CAP_$cap"); done
cleanup() {
    # This exact mktemp directory is rebound alone. Refuse nested mounts.
    if "${box[@]}" bash -ec '[[ $(findmnt -Rrn -o TARGET /work | wc -l) == 1 ]]; find /work -xdev -depth -mindepth 1 -delete'; then
        rmdir "$work"
    else
        echo "Cleanup stopped at $work. Inspect its mounts before removing it." >&2
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$work/inputs/builder"
cp -R "$builder"/{compose.sh,configure-root.sh,config} "$work/inputs/builder/"
cp -R "$project"/{branding,system,live} "$work/inputs/"
mkdir -p "$work/inputs/desktop"
cp -R "$project/desktop/instantwm" "$work/inputs/desktop/"
rpmspec -q --qf '/desktop-rpms/%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}.rpm\n' \
    "$project/packages/instantos.spec" > "$work/local-rpms.txt"
rpmspec -q --qf '/desktop-rpms/%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}.rpm\n' "$project/packages/silen-installer.spec" >> "$work/local-rpms.txt"
rpmspec -q --qf '/desktop-rpms/%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}.rpm\n' "$project/packages/nocturne-launcher.spec" >> "$work/local-rpms.txt"
printf '/prebuilt-rpms/%s\n' "$instantwm_rpm" >> "$work/local-rpms.txt"
inputs=(--ro-bind "$work/inputs" /src
    --ro-bind "$builder/cache/fedora45" /fedora
    --ro-bind "$prebuilt" /prebuilt-rpms
    --ro-bind "$builder/cache/rpmbuild/RPMS/x86_64" /desktop-rpms)
"${box[@]}" "${inputs[@]}" --dev /work/root/dev --proc /work/root/proc \
    --tmpfs /work/root/run /bin/bash /src/builder/compose.sh install
"${box[@]}" "${inputs[@]}" /bin/bash /src/builder/compose.sh image
# Work and output are siblings on the same filesystem. Publish as one rename.
mv -T "$work/export" "output/$run"
echo "Published output/$run in $((SECONDS-start)) seconds"
