#!/usr/bin/env bash
set -euo pipefail
umask 022

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
work="$out/work/kernel"
image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
jobs="${JOBS:-$(nproc)}"

die() { printf 'silen-kbuild: %s\n' "$*" >&2; exit 1; }

mode="${1:-latest}"
[[ "$mode" == selected || "$mode" == latest ]] || die "use make kernel"
[[ "${REBUILD:-0}" == 0 || "$REBUILD" == 1 ]] || die "REBUILD must be 0 or 1"
for dir in "$work/sources" "$out/logs" "$out/packages"; do
    [[ "$(realpath -m -- "$dir")" == "$dir" ]] || die "unsafe directory $dir"
    mkdir -p -- "$dir"
done
log="$(mktemp "$out/logs/kernel-XXXXXXXX")"; mv -- "$log" "$log.log"; log="$log.log"
printf 'Kernel build log: %s\n' "$log"
exec > >(tee -a "$log") 2>&1

download() {
    local url="$1" dest="$2"
    [[ -f "$dest" ]] && return 0
    curl -fLSs --proto '=https' --proto-redir '=https' --connect-timeout 30 --max-time 1800 --retry 2 -o "$dest.part" "$url"
    mv -T -- "$dest.part" "$dest"
}

version="${VERSION:-}"
if [[ -z "$version" && "$mode" == selected && -f "$work/selected" ]]; then
    read -r version _ < "$work/selected"
    [[ -n "$version" ]] || die "empty kernel selection"
fi
if [[ -z "$version" ]]; then
    version="$(curl -fLSs --proto '=https' --proto-redir '=https' https://www.kernel.org/releases.json |
        python3 -c '
import json, re, sys
versions = (r["version"] for r in json.load(sys.stdin)["releases"]
            if r["moniker"] in ("mainline", "stable") and not r["iseol"])
print(max((v for v in versions if re.fullmatch(r"[1-9][0-9]*\.[0-9]+(\.[0-9]+)?", v)),
          key=lambda v: tuple(map(int, v.split(".")))))
')"
fi
[[ "$version" =~ ^[1-9][0-9]*\.[0-9]+(\.[0-9]+)?$ ]] || die "invalid stable version $version"
compiler="$(podman run --rm --pull=never --network none --cap-drop=ALL \
    --security-opt no-new-privileges "$image" bash -ec '
        sha256sum "$(command -v gcc)" "$(gcc -print-prog-name=cc1)" \
            "$(command -v ld)" "$(command -v as)"
        make --version
        pahole --version
    ')"
recipe="$( {
    sed -n "/<<'BUILD'$/,/^BUILD$/p" "$project/kernel/build.sh"
    sha256sum < "$project/kernel/config"
    printf '%s\n' "$compiler"
} |
    sha256sum | cut -d' ' -f1)"

set_package_paths() {
    package="linux-$version-$1-x86_64.spk"
    headers="linux-headers-$version-$1-x86_64.spk"
    stamp="$work/linux-$version-$1.sha256"
}

package_checksums() {
    (cd -- "$out/packages"; sha256sum "$package" "$headers")
}
select_kernel() {
    printf '%s %s\n' "$version" "$package_release" > "$work/selected.tmp"
    mv -T -- "$work/selected.tmp" "$work/selected"
}

shopt -s nullglob
last_release=0
cached_release=0
for path in "$out/packages/linux-$version-"*-x86_64.spk "$out/packages/linux-headers-$version-"*-x86_64.spk; do
    candidate="${path##*-$version-}"
    candidate="${candidate%-x86_64.spk}"
    [[ "$candidate" =~ ^[1-9][0-9]{0,5}$ ]] || continue
    if ((candidate > last_release)); then last_release="$candidate"; fi
    if [[ "${REBUILD:-0}" == 1 || "${path##*/}" == linux-headers-* ]] || ((candidate <= cached_release)); then
        continue
    fi
    set_package_paths "$candidate"
    if [[ -f "$stamp" && ! -L "$stamp" && "$(head -n1 "$stamp")" == "$recipe" &&
          ! -L "$path" && -f "$out/packages/$headers" && ! -L "$out/packages/$headers" &&
          "$(tail -n +2 "$stamp")" == "$(package_checksums)" ]] &&
        "$out/work/spk" verify "$path" && "$out/work/spk" verify "$out/packages/$headers"; then
        cached_release="$candidate"
    fi
done
if ((cached_release > 0)); then
    package_release="$cached_release"
    select_kernel
    printf 'Using verified Linux %s release %s packages\n' "$version" "$package_release"
    exit
fi
package_release=$((last_release + 1))
set_package_paths "$package_release"
printf 'Building Linux %s\n' "$version"
"$project/bootstrap/environment.sh" resources 8
archive="linux-$version.tar"
url="https://cdn.kernel.org/pub/linux/kernel/v${version%%.*}.x"
download "$url/$archive.xz" "$work/sources/$archive.xz"
download "$url/$archive.sign" "$work/sources/$archive.sign"

build="$work/build-$version"
if [[ ! -d "$build/linux-$version" ]]; then
    old_parent="$(for candidate in "$work"/build-"$version"-*/linux-"$version"; do
        [[ -d "$candidate" ]] && python3 -c 'import os,sys; print(int(os.stat(sys.argv[1]).st_mtime), sys.argv[1])' "${candidate%/linux-$version}"
    done | sort -nr | head -n1 | cut -d' ' -f2-)"
    if [[ -n "$old_parent" && ! -e "$build" ]]; then
        mv -T -- "$old_parent" "$build"
    fi
fi
install -d -m 700 "$build" "$build/gnupg"
rm -rf -- "$build/linux" "$build/linux-headers"
rm -f -- "$build/release"
trap 'printf "Kernel build files: %s\n" "$build"' ERR
if [[ ! -d "$build/linux-$version" ]]; then
    gpg=(gpg --no-options --homedir "$build/gnupg" --batch)
    keys=(647F28654894E3BD457199BE38DBBDC86092693E E27E5D8A3403A2EF66873BBCDEA66FF797772CDC)
    signer="$("${gpg[@]}" --list-packets "$work/sources/$archive.sign" |
        sed -n 's/.*issuer fpr v4 \([0-9A-F]\{40\}\)).*/\1/p' | head -n1)"
    case "$signer" in
        "${keys[0]}"|"${keys[1]}") ;;
        *) die "unknown kernel release signer: $signer" ;;
    esac
    download "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$signer" "$work/sources/key-$signer.asc"
    "${gpg[@]}" --import "$work/sources/key-$signer.asc"
    "${gpg[@]}" --export "$signer" > "$build/gnupg/trusted.gpg"
    xz -dc -- "$work/sources/$archive.xz" > "$build/$archive"
    gpgv --homedir "$build/gnupg" --keyring trusted.gpg --status-fd 1 \
        "$work/sources/$archive.sign" "$build/$archive" |
        awk -v expected="$signer" '$2 == "VALIDSIG" && $NF == expected {valid=1} END {exit !valid}'
fi

cp -- "$project/kernel/config" "$build/config"
[[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] || die "rootless Podman is required"
podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$build:/build:Z" -w /build \
    "$image" bash -s -- "$version" "$jobs" "$package_release" <<'BUILD'
set -euo pipefail
version="$1"
jobs="$2"
package_release="$3"
if [[ ! -d "linux-$version" ]]; then
    tar -xf "linux-$version.tar"
fi
rm -f -- "linux-$version.tar"
cd "linux-$version"

make KCONFIG_ALLCONFIG=/build/config allnoconfig
scripts/config --set-str LOCALVERSION "-silen.$package_release"
make olddefconfig
awk 'NR == FNR { enabled[$0] = 1; next }
     /^CONFIG_/ && !($0 in enabled) {
         print "Kernel configuration lost " $0 > "/dev/stderr"
         missing = 1
     }
     END { exit missing }' .config /build/config
make -j"$jobs" bzImage modules
release="$(make -s kernelrelease)"
install -Dm644 arch/x86/boot/bzImage "/build/linux/root/boot/vmlinuz-$release"
install -Dm644 .config "/build/linux/root/boot/config-$release"
make INSTALL_MOD_PATH=/build/linux/root INSTALL_MOD_STRIP=1 modules_install
if [[ -d /build/linux/root/lib/modules && ! -L /build/linux/root/lib ]]; then
    mkdir -p /build/linux/root/usr/lib
    mv /build/linux/root/lib/modules /build/linux/root/usr/lib/
    rmdir /build/linux/root/lib
fi
modules="/build/linux/root/usr/lib/modules/$release"
[[ -d "$modules" ]]
for module in i915 xe amdgpu nouveau virtio-gpu cfg80211 mac80211 mac80211_hwsim \
        iwlwifi iwlmvm rtl8xxxu rtw88_8822ce rtw88_8822bu rtw89_8852be \
        mt7921e mt7921u ath9k ath9k_htc ath10k_pci ath11k_pci brcmfmac; do
    [[ -n "$(find "$modules/kernel" -name "$module.ko" -print -quit)" ]] ||
        { printf 'Missing installed kernel module %s\n' "$module" >&2; exit 1; }
done
rm -f -- "$modules/build" "$modules/source"
ln -s "../../../src/linux-$release" "$modules/build"

headers="/build/linux-headers/root/usr/src/linux-$release"
make INSTALL_HDR_PATH=/build/linux-headers/root/usr headers_install
mkdir -p "$headers"
if [[ -f scripts/package/install-extmod-build ]]; then
    srctree=. SRCARCH=x86 CC=gcc HOSTCC=gcc sh scripts/package/install-extmod-build "$headers"
else
    cp -a arch include scripts tools Kbuild Makefile Module.symvers .config "$headers/"
    find "$headers" -type f \( -name '*.o' -o -name '*.cmd' \) -delete
fi
printf '%s\n' "$release" > /build/release

for name in linux linux-headers; do
    cd "/build/$name"
    depends='[]'
    if [[ "$name" == linux-headers ]]; then depends='["linux"]'; fi
    cat > metadata.toml <<META
name = "$name"
version = "$version"
release = $package_release
architecture = "x86_64"
description = "$name for Silen Linux"
license = "GPL-2.0-only"
upstream_url = "https://www.kernel.org/"
depends = $depends
META
done
BUILD

for name in linux linux-headers; do
    (cd -- "$build"; "$out/work/spk" pack "$name/metadata.toml" "$name/root")
    "$out/work/spk" verify "$build/$name-$version-$package_release-x86_64.spk"
done
for name in linux linux-headers; do
    mv -T -- "$build/$name-$version-$package_release-x86_64.spk" "$out/packages/$name-$version-$package_release-x86_64.spk"
done
{
    printf '%s\n' "$recipe"
    package_checksums
} > "$build/packages.sha256"
mv -T -- "$build/packages.sha256" "$stamp"
select_kernel
printf 'Kernel build tree: %s\n' "$build"
printf 'Packages saved in %s\n' "$out/packages"
