#!/usr/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p cache/upstream cache/rpmbuild/tmp
spec="$PWD/../packages/instantos.spec"
sources="$PWD/cache/upstream"
# The source manifest is fixed. Do not use the host's build date or hostname.
export SOURCE_DATE_EPOCH=1795737600
build_rpm() {
rpmbuild -ba --define "_tmppath %{_topdir}/tmp" --define "_topdir $PWD/cache/rpmbuild" --define "_sourcedir $sources" \
    --define '_buildhost silen' --define 'use_source_date_epoch_as_buildtime 1' \
    --define 'clamp_mtime_to_source_date_epoch 1' "$1"
}
# Lock Rust dependencies into each source RPM. The RPM builds run offline
# and a clean checkout only needs the snapshot and the public Cargo sources.
stage=$(mktemp -d "$PWD/cache/desktop-source.XXXXXXXX")
trap 'find "$stage" -depth -delete' EXIT
package_rust() {
    local source_dir=$1 rpm_spec=$2 entry
    shift 2
    local source_root="$stage/$source_dir"
    install -d "$source_root/.cargo"
    for entry in Cargo.toml Cargo.lock LICENSE README.md src "$@"; do
        cp -R "../desktop/$source_dir/$entry" "$source_root/"
    done
    (
        cd "$source_root"
        CARGO_HOME="$sources/../${source_dir%%-*}-cargo" cargo vendor --locked vendor > .cargo/config.toml
    )
    tar --sort=name --mtime="@$SOURCE_DATE_EPOCH" --owner=0 --group=0 --numeric-owner \
        -C "$stage" -czf "$sources/$source_dir.tar.gz" "$source_dir"
    build_rpm "../packages/$rpm_spec"
}

if [[ ${1:-} == --rebuild-instantwm && $# == 1 ]]; then
    install -m644 ../packages/instantwm-monitor-config-ownership.patch "$sources/"
    export CARGO_TARGET_DIR="$PWD/cache/instantwm-source-target"
    package_rust instantwm-source instantwm.spec build.rs instantwm.1 resources tests
    exit
fi
if (( $# )); then
    echo "Usage: $0 [--rebuild-instantwm]" >&2
    exit 2
fi

while read -r url; do
    path=${url##*/}
    if [[ ! -f $sources/$path ]]; then
        curl --fail --location --retry 3 --proto '=https' "${url%%#*}" -o "$sources/$path.part"
        mv "$sources/$path.part" "$sources/$path"
    fi
done < <(rpmspec -P "$spec" | sed -n 's/^Source[0-9]*: //p')
(cd "$sources" && sha256sum -c ../../../packages/upstream.sha256)
build_rpm "$spec"
tar --sort=name --mtime="@$SOURCE_DATE_EPOCH" --owner=0 --group=0 --numeric-owner -C .. -czf "$sources/installer.tar.gz" installer
install -m644 ../branding/plymouth/installer-pic.png "$sources/installer-pic.png"
build_rpm ../packages/silen-installer.spec

package_rust nocturne-launcher nocturne-launcher.spec
