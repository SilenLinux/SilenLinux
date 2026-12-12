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
        module_name=nvidia
        flavor='kernel-open'
        module_license="MIT OR GPL-2.0-only"
        ;;
    nvidia-legacy)
        name=nvidia-580xx-utils
        version=580.196.11
        digest=cb77267538bfc7823ff14fb1a7834a91e541d8568c93b2ab7ead63f8f7ddea5d
        module_name=nvidia-580xx
        flavor=kernel
        module_license=LicenseRef-NVIDIA-Driver
        ;;
    *) printf 'Choose nvidia or nvidia-legacy\n' >&2; exit 1 ;;
esac
operation="${2:-userspace}"
package_version="$version"
package_release=2
depends='["glibc", "libdrm", "libglvnd", "libx11", "libxcb", "libxext", "mesa", "vulkan-loader", "wayland"]'
description="NVIDIA $version graphics libraries and firmware"
license=LicenseRef-NVIDIA-Driver
case "$operation" in
    modules|modules-filename)
        kernel="${3:-}"
        revision="${4:-}"
        [[ "$kernel" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ && "$revision" =~ ^[1-9][0-9]*$ ]] ||
            { printf 'Invalid NVIDIA kernel selection\n' >&2; exit 1; }
        release="$kernel-silen.$revision"
        name="$module_name"
        package_version="$version+linux$release"
        package_release=2
        description="NVIDIA $version modules for Linux $release"
        license="$module_license"
        depends='["linux"]'
        ;;
    userspace|filename) ;;
    *) printf 'Unknown NVIDIA build operation %s\n' "$operation" >&2; exit 1 ;;
esac
archive="$name-$package_version-$package_release-x86_64.spk"
package="$out/packages/$archive"
if [[ "$operation" == filename || "$operation" == modules-filename ]]; then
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
    ln -s libnvidia-allocator.so.1 "$root/usr/lib/libnvidia-allocator.so"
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
    install -Dm755 nvidia-modprobe "$root/usr/bin/nvidia-modprobe"
    install -d "$root/usr/lib/modprobe.d"
    printf 'blacklist nouveau\n' > "$root/usr/lib/modprobe.d/silen-nvidia.conf"
}

stage_modules() {
    local installer="$1" release="$2" name="$3" flavor="$4" jobs="$5" driver_version="$6" module
    install -d /work/headers
    tar --zstd -xf /inputs/headers.spk --no-same-owner --no-same-permissions -C /work/headers
    local headers="/work/headers/root/usr/src/linux-$release"
    local module_dir="/work/root/usr/lib/modules/$release/updates/nvidia"
    [[ -s "$headers/Module.symvers" && "$(make -s -C "$headers" kernelrelease)" == "$release" ]]
    tar --zstd -xOf /inputs/kernel.spk "root/boot/config-$release" > "$headers/.config"
    [[ -s "$headers/.config" ]]
    sh "/sources/$installer" --extract-only --target /work/vendor
    ARCH=x86_64 make -C "/work/vendor/$flavor" -j"$jobs" SYSSRC="$headers" SYSOUT="$headers" \
        KERNEL_UNAME="$release" CC=gcc modules
    install -d "$module_dir"
    for module in nvidia nvidia-drm nvidia-modeset nvidia-uvm nvidia-peermem; do
        [[ "$(modinfo -F vermagic "/work/vendor/$flavor/$module.ko")" == "$release "* ]]
        [[ "$(modinfo -F version "/work/vendor/$flavor/$module.ko")" == "$driver_version" ]]
        install -m644 -- "/work/vendor/$flavor/$module.ko" "$module_dir/"
    done
    install -Dm644 /work/vendor/LICENSE "/work/root/usr/share/licenses/$name/LICENSE"
}

metadata="$(cat <<META
name = "$name"
version = "$package_version"
release = $package_release
architecture = "x86_64"
description = "$description"
license = "$license"
upstream_url = "https://www.nvidia.com/en-us/drivers/unix/"
depends = $depends
META
)"
exec 9>"$sources/$name.lock"
flock 9
volumes=()
kernel_input=
if [[ "$operation" == modules ]]; then
    headers="$out/packages/linux-headers-$kernel-$revision-x86_64.spk"
    kernel_archive="$out/packages/linux-$kernel-$revision-x86_64.spk"
    for input in "$headers" "$kernel_archive"; do
        [[ -f "$input" && ! -L "$input" ]] || { printf 'Missing kernel package %s\n' "$input" >&2; exit 1; }
    done
    kernel_input="$(sha256sum "$headers" "$kernel_archive" | cut -d' ' -f1)"
    jobs="${JOBS:-1}"
    [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { printf 'Invalid NVIDIA job count\n' >&2; exit 1; }
    stage=stage_modules
    arguments=("$installer" "$release" "$name" "$flavor" "$jobs" "$version")
    volumes=(-v "$headers:/inputs/headers.spk:ro,z" -v "$kernel_archive:/inputs/kernel.spk:ro,z")
else
    stage=stage_driver
    arguments=("$installer" "$version" "$name")
fi
inputs="$( {
    declare -f "$stage"
    printf '%s\n' "$digest" "$metadata"
    if [[ -n "$kernel_input" ]]; then printf '%s\n' "$kernel_input"; fi
    podman image inspect --format '{{.Id}}' "$image"
} )"
key="$(printf '%s\n' "$inputs" | sha256sum | cut -d' ' -f1)"
if [[ -f "$stamp" && ! -L "$stamp" && -f "$package" && ! -L "$package" ]]; then
    mapfile -t record < "$stamp"
    legacy_key="$( { printf '%s\n' "$inputs"; sha256sum < "$spk"; } | sha256sum | cut -d' ' -f1)"
    if [[ "${record[0]:-}" == "$key" || "${record[0]:-}" == "$legacy_key" ]] &&
        [[ "${record[1]:-}" == "$(sha256sum < "$package")" ]] && "$spk" verify "$package"; then
        if [[ "${record[0]}" != "$key" ]]; then
            updated_stamp="$(mktemp "$out/cache/$archive.XXXXXXXX")"
            printf '%s\n' "$key" "${record[1]}" > "$updated_stamp"
            mv -T -- "$updated_stamp" "$stamp"
        fi
        printf 'Using %s\n' "$archive"
        exit
    fi
fi

if [[ "$operation" == modules ]]; then
    "$spk" verify "$headers"
    "$spk" verify "$kernel_archive"
fi
"$project/bootstrap/environment.sh" resources 6
exec 8>"$sources/$installer.lock"
flock 8
if [[ ! -f "$sources/$installer" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 -o "$sources/$installer.part" \
        "https://download.nvidia.com/XFree86/Linux-x86_64/$version/$installer"
    printf '%s  %s\n' "$digest" "$sources/$installer.part" | sha256sum -c -
    mv -T -- "$sources/$installer.part" "$sources/$installer"
fi
printf '%s  %s\n' "$digest" "$sources/$installer" | sha256sum -c -
flock -u 8
scratch="$(mktemp -d "$out/work/$name-XXXXXXXX")"
trap 'printf "NVIDIA package staging: %s\n" "$scratch" >&2' ERR
[[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] || exit 1
{
    printf 'set -euo pipefail\n'
    declare -f "$stage"
    printf '%s "$@"\n' "$stage"
} | podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt=no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$sources:/sources:ro,z" -v "$scratch:/work:Z" \
    "${volumes[@]}" -w /work "$image" bash -s -- "${arguments[@]}"

printf '%s\n' "$metadata" > "$scratch/metadata.toml"
(cd -- "$scratch"; "$spk" pack metadata.toml root)
"$spk" verify "$scratch/$archive"
{ printf '%s\n' "$key"; sha256sum < "$scratch/$archive"; } > "$scratch/sha256"
mv -T -- "$scratch/$archive" "$package"
mv -T -- "$scratch/sha256" "$stamp"
rm -rf -- "$scratch"
