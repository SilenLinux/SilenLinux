#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
work="$out/work/bootstrap"
scratch="$(mktemp -d "$out/work/package-seat-runtime-XXXXXXXX")"
trap 'printf "Seat runtime packaging files: %s\n" "$scratch" >&2' ERR

pack() {
    local name="$1" version="$2" release="$3" desc="$4" license="$5" url="$6" depends="$7"
    local archive="$name-$version-$release-x86_64.spk"
    cat > "$scratch/metadata.toml" <<META
name = "$name"
version = "$version"
release = $release
architecture = "x86_64"
description = "$desc"
license = "$license"
upstream_url = "$url"
depends = $depends
META
    (cd -- "$scratch"; "$out/work/spk" pack metadata.toml "$name")
    "$out/work/spk" verify "$scratch/$archive"
    if [[ -f "$out/packages/$archive" ]]; then
        cmp -- "$out/packages/$archive" "$scratch/$archive"
    else
        mv -T -- "$scratch/$archive" "$out/packages/$archive"
    fi
    sha256sum "$out/packages/$archive"
}

for name in attr acl; do
    mkdir "$scratch/lib$name"
    cp -a --reflink=auto "$work/$name/usr" "$scratch/lib$name/"
    rm -f -- "$scratch/lib$name/usr/lib/"*.la
done
pack libattr 2.5.2 1 'Extended attribute library and tools' \
    'LGPL-2.1-or-later AND GPL-2.0-or-later' https://savannah.nongnu.org/projects/attr/ '["glibc"]'
pack libacl 2.3.2 1 'POSIX access-control lists and tools' \
    'LGPL-2.1-or-later AND GPL-2.0-or-later' https://savannah.nongnu.org/projects/acl/ '["glibc", "libattr"]'

mkdir "$scratch/systemd"
cp -a --reflink=auto "$work/systemd-acl/"{etc,usr} "$scratch/systemd/"
payload="$scratch/systemd"
for command in "$payload/usr/sbin/"*; do
    name="${command##*/}"
    case "$name" in
        halt|poweroff|reboot|init) continue ;;
    esac
    [[ ! -e "$payload/usr/bin/$name" && ! -L "$payload/usr/bin/$name" ]]
    mv -T -- "$command" "$payload/usr/bin/$name"
done
rm -r -- "$payload/usr/sbin"
rm -f -- "$payload/usr/lib/systemd/system/"'system-systemd\x2dmute\x2dconsole.slice'
grep -q 'RUN{builtin}+="uaccess"' "$payload/usr/lib/udev/rules.d/73-seat-late.rules"
pack systemd 262.2 2 'System and service manager with seat ACL support' LGPL-2.1-or-later \
    https://systemd.io/ '["glibc", "kmod", "libacl", "libcap", "libxcrypt", "openssl", "pam", "util-linux"]'
rm -rf -- "$scratch"
