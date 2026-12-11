#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
sources="$out/cache/sources/nvidia"

case "${1:-}" in
    nvidia)
        name=nvidia-utils
        version=610.57.04
        digest=83619d878211aadf4c7e1c5de3d2a865c9936fb2dfa5c1b4c3aabccc20c3f283
        ;;
    nvidia-legacy)
        name=nvidia-580xx-utils
        version=580.196.11
        digest=cb77267538bfc7823ff14fb1a7834a91e541d8568c93b2ab7ead63f8f7ddea5d
        ;;
    *) printf 'Choose nvidia or nvidia-legacy\n' >&2; exit 1 ;;
esac
archive="$name-$version-1-x86_64.spk"
package="$out/packages/$archive"
if [[ "${2:-}" == filename ]]; then
    printf '%s\n' "$package"
    exit
fi
installer="NVIDIA-Linux-x86_64-$version-no-compat32.run"
spk="$out/work/spk"
stamp="$out/cache/$archive.sha256"
image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
for dir in "$sources" "$out/work" "$out/packages"; do
    [[ "$(realpath -m -- "$dir")" == "$dir" ]] || { printf 'Unsafe build path %s\n' "$dir" >&2; exit 1; }
    mkdir -p -- "$dir"
done

stage_driver() {
    local installer="$1" version="$2" name="$3" library soname file
    sh "/sources/$installer" --extract-only --target /work/vendor
    cd /work/vendor
    local root=/work/root
    install -d "$root/usr/lib/gbm" "$root/usr/lib/firmware/nvidia/$version" \
        "$root/usr/share/egl/egl_external_platform.d" "$root/usr/share/vulkan/icd.d" \
        "$root/usr/share/vulkan/implicit_layer.d"
    local libraries=(
        lib{EGL,GLX,GLESv1_CM,GLESv2}_nvidia.so."$version"
        libnvidia-{allocator,cfg,eglcore,glcore,glsi,glvkspirv,gpucomp,ml,present,tls,wayland-client}.so."$version"
        lib{cuda,nvidia-ptxjitcompiler}.so."$version"
        libnvidia-egl-{gbm,wayland,xcb,xlib}.so.*
    )
    if [[ -f 09_nvidia_wayland2.json ]]; then
        libraries+=(libnvidia-egl-wayland2.so.*)
    fi
    for library in "${libraries[@]}"; do
        install -m644 -- "$library" "$root/usr/lib/"
        soname="$(readelf -d -- "$library" | awk -F'[][]' '/\(SONAME\)/ {print $2}')"
        [[ "$soname" =~ ^lib[A-Za-z0-9._+-]+\.so\.[0-9]+([.][0-9]+)*$ ]]
        if [[ "$soname" != "$library" ]]; then
            ln -s -- "$library" "$root/usr/lib/$soname"
        fi
    done
    ln -s ../libnvidia-allocator.so.1 "$root/usr/lib/gbm/nvidia-drm_gbm.so"
    install -Dm644 10_nvidia.json "$root/usr/share/glvnd/egl_vendor.d/10_nvidia.json"
    for file in 10_nvidia_wayland.json 15_nvidia_gbm.json 20_nvidia_xcb.json 20_nvidia_xlib.json; do
        install -m644 -- "$file" "$root/usr/share/egl/egl_external_platform.d/"
    done
    if [[ -f 09_nvidia_wayland2.json ]]; then
        install -m644 09_nvidia_wayland2.json "$root/usr/share/egl/egl_external_platform.d/"
    fi
    install -m644 nvidia_icd.json "$root/usr/share/vulkan/icd.d/"
    install -m644 nvidia_layers.json "$root/usr/share/vulkan/implicit_layer.d/"
    install -m644 firmware/*.bin "$root/usr/lib/firmware/nvidia/$version/"
    install -Dm644 LICENSE "$root/usr/share/licenses/$name/LICENSE"
    install -Dm755 nvidia-smi "$root/usr/bin/nvidia-smi"
    install -d "$root/usr/lib/modprobe.d"
    printf 'blacklist nouveau\n' > "$root/usr/lib/modprobe.d/silen-nvidia.conf"
}

metadata="$(cat <<META
name = "$name"
version = "$version"
release = 1
architecture = "x86_64"
description = "NVIDIA $version graphics libraries and firmware"
license = "LicenseRef-NVIDIA-Driver"
upstream_url = "https://www.nvidia.com/en-us/drivers/unix/"
depends = ["glibc", "libdrm", "libglvnd", "libx11", "libxcb", "libxext", "mesa", "vulkan-loader", "wayland"]
META
)"
key="$( {
    declare -f stage_driver
    printf '%s\n' "$digest" "$metadata"
    podman image inspect --format '{{.Id}}' "$image"
    sha256sum < "$spk"
} | sha256sum | cut -d' ' -f1)"
exec 9>"$sources/$name.lock"
flock 9
if [[ -f "$stamp" && -f "$package" &&
      "$(cat "$stamp")" == "$(printf '%s\n' "$key"; sha256sum < "$package")" ]] &&
    "$spk" verify "$package"; then
    printf 'Using %s\n' "$archive"
    exit
fi

"$project/bootstrap/environment.sh" resources 6
if [[ ! -f "$sources/$installer" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 -o "$sources/$installer.part" \
        "https://download.nvidia.com/XFree86/Linux-x86_64/$version/$installer"
    printf '%s  %s\n' "$digest" "$sources/$installer.part" | sha256sum -c -
    mv -T -- "$sources/$installer.part" "$sources/$installer"
fi
printf '%s  %s\n' "$digest" "$sources/$installer" | sha256sum -c -
scratch="$(mktemp -d "$out/work/$name-XXXXXXXX")"
trap 'printf "NVIDIA package staging: %s\n" "$scratch" >&2' ERR
[[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] || exit 1
{
    printf 'set -euo pipefail\n'
    declare -f stage_driver
    printf 'stage_driver "$@"\n'
} | podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt=no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$sources:/sources:ro,z" -v "$scratch:/work:Z" \
    -w /work "$image" bash -s -- "$installer" "$version" "$name"

printf '%s\n' "$metadata" > "$scratch/metadata.toml"
(cd -- "$scratch"; "$spk" pack metadata.toml root)
"$spk" verify "$scratch/$archive"
{ printf '%s\n' "$key"; sha256sum < "$scratch/$archive"; } > "$scratch/sha256"
mv -T -- "$scratch/$archive" "$package"
mv -T -- "$scratch/sha256" "$stamp"
rm -rf -- "$scratch"
