#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
sources="$out/work/bootstrap/sources"
version=20261124
profile="${1:-wifi}"
revision=1
case "$profile" in
    wifi)
        description="Firmware for supported network adapters"
        revision=3
        prefixes=(intel/iwlwifi/ iwlwifi- mediatek/WIFI mediatek/mt7925/WIFI
            mediatek/mt7927/WIFI mediatek/mt7610 mediatek/mt7662 mt7662 rtlwifi/ rtw88/ rtw89/
            ath9k_htc/ htc_ ath10k/ ath11k/ cypress/cyfmac brcm/brcmfmac rtl_nic/)
        ;;
    graphics)
        description="Firmware for supported graphics devices"
        prefixes=(amdgpu/ i915/ xe/ nvidia/)
        ;;
    *)
        printf 'Unknown firmware profile %s\n' "$profile" >&2
        exit 1
        ;;
esac
name="linux-firmware-$profile"
file="$name-$version-$revision-x86_64.spk"
if [[ "${2:-}" == filename ]]; then
    printf '%s\n' "$out/packages/$file"
    exit
fi
archive="linux-firmware-$version.tar.xz"
digest=2cabe10253005f55bf4bbc0ebb25c0964d66f7c4121ffa47853ff1e70ea1aa54
stamp="$out/cache/$file.sha256"
key="$( { sed -n '/^podman run /,/^BUILD$/p' "$0"; printf '%s\n' "$digest" "$description" "${prefixes[@]}"; } | sha256sum )"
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
    -w /work "$SILEN_DEV_IMAGE" bash -s -- "$version" "$name" "${prefixes[@]}" <<'BUILD'
set -euo pipefail
version="$1"
name="$2"
shift 2
tar -xf "/sources/linux-firmware-$version.tar.xz"
cd "linux-firmware-$version"
licenses="/work/root/usr/share/licenses/$name"
mkdir -p /work/root/usr/lib/firmware "$licenses"
for prefix in "$@"; do
    sh copy-firmware.sh -p "$prefix" /work/root/usr/lib/firmware
done
install -m644 WHENCE LICENSE LICENSE-CRITERIA.md "$licenses/"
cp -a -- LICENSES "$licenses/"
if [[ -n "$(find /work/root/usr/lib/firmware -xtype l -print -quit)" ]]; then
    find /work/root/usr/lib/firmware -xtype l -print
    exit 1
fi
BUILD
cat > "$scratch/metadata.toml" <<META
name = "$name"
version = "$version"
release = $revision
architecture = "x86_64"
description = "$description"
license = "LicenseRef-Linux-Firmware"
upstream_url = "https://gitlab.com/kernel-firmware/linux-firmware"
META
(cd -- "$scratch"; "$out/work/spk" pack metadata.toml root)
"$out/work/spk" verify "$scratch/$file"
{ printf '%s\n' "$key"; sha256sum < "$scratch/$file"; } > "$scratch/sha256"
mv -T -- "$scratch/$file" "$out/packages/$file"
mv -T -- "$scratch/sha256" "$stamp"
rm -rf -- "$scratch"
