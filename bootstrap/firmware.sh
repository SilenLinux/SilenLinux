#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
sources="$out/work/bootstrap/sources"
version=20261124
name=linux-firmware-wifi
file="$name-$version-1-x86_64.spk"
if [[ "${1:-}" == filename ]]; then
    printf '%s\n' "$out/packages/$file"
    exit
fi
archive="linux-firmware-$version.tar.xz"
digest=2cabe10253005f55bf4bbc0ebb25c0964d66f7c4121ffa47853ff1e70ea1aa54
stamp="$out/cache/$file.sha256"
key="$(sha256sum < "$0")"
if [[ -f "$stamp" && -f "$out/packages/$file" &&
      "$(cat "$stamp")" == "$(printf '%s\n' "$key"; sha256sum < "$out/packages/$file")" ]]; then
    "$out/work/spk" verify "$out/packages/$file"
    printf 'Using %s\n' "$file"
    exit
fi
printf 'Building %s\n' "$file"
"$project/bootstrap/environment.sh" resources 4
[[ "$(realpath -m -- "$sources")" == "$sources" ]] || { printf 'Unsafe firmware source path\n' >&2; exit 1; }
install -d "$sources"
if [[ ! -f "$sources/$archive" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 -o "$sources/$archive.part" \
        "https://cdn.kernel.org/pub/linux/kernel/firmware/$archive"
    printf '%s  %s\n' "$digest" "$sources/$archive.part" | sha256sum -c -
    mv -T -- "$sources/$archive.part" "$sources/$archive"
fi
printf '%s  %s\n' "$digest" "$sources/$archive" | sha256sum -c -
scratch="$(mktemp -d "$out/work/firmware-XXXXXXXX")"
trap 'printf "Firmware build files: %s\n" "$scratch"' ERR
podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$sources:/sources:ro,z" -v "$scratch:/work:Z" \
    -w /work "$SILEN_DEV_IMAGE" bash -s -- "$version" <<'BUILD'
set -euo pipefail
version="$1"
tar -xf "/sources/linux-firmware-$version.tar.xz"
cd "linux-firmware-$version"
mkdir -p /work/root/usr/lib/firmware /work/root/usr/share/licenses/linux-firmware-wifi
for prefix in intel/iwlwifi/ iwlwifi- mediatek/WIFI rtw89/rtw8852b ath11k/ cypress/cyfmac brcm/brcmfmac rtl_nic/rtl815; do
    sh copy-firmware.sh -p "$prefix" /work/root/usr/lib/firmware
done
install -m644 WHENCE LICENSE LICENSE-CRITERIA.md /work/root/usr/share/licenses/linux-firmware-wifi/
cp -a -- LICENSES /work/root/usr/share/licenses/linux-firmware-wifi/
if [[ -n "$(find /work/root/usr/lib/firmware -xtype l -print -quit)" ]]; then
    find /work/root/usr/lib/firmware -xtype l -print
    exit 1
fi
BUILD
cat > "$scratch/metadata.toml" <<META
name = "$name"
version = "$version"
release = 1
architecture = "x86_64"
description = "Firmware for supported network adapters"
license = "LicenseRef-Linux-Firmware"
upstream_url = "https://gitlab.com/kernel-firmware/linux-firmware"
META
(cd -- "$scratch"; "$out/work/spk" pack metadata.toml root)
"$out/work/spk" verify "$scratch/$file"
{ printf '%s\n' "$key"; sha256sum < "$scratch/$file"; } > "$scratch/sha256"
mv -T -- "$scratch/$file" "$out/packages/$file"
mv -T -- "$scratch/sha256" "$stamp"
rm -rf -- "$scratch"
