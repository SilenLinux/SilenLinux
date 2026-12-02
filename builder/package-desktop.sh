#!/usr/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p cache/upstream cache/rpmbuild/tmp
spec="$PWD/../packages/instantos.spec"
sources="$PWD/cache/upstream"
while read -r url; do
    path=${url##*/}
    if [[ ! -f $sources/$path ]]; then
        curl --fail --location --retry 3 --proto '=https' "${url%%#*}" -o "$sources/$path.part"
        mv "$sources/$path.part" "$sources/$path"
    fi
done < <(rpmspec -P "$spec" | sed -n 's/^Source[0-9]*: //p')
(cd "$sources" && sha256sum -c ../../../packages/upstream.sha256)
# The source manifest is fixed. Do not use the host's build date or hostname.
export SOURCE_DATE_EPOCH=1795737600
build_rpm() {
rpmbuild -ba --define "_tmppath %{_topdir}/tmp" --define "_topdir $PWD/cache/rpmbuild" --define "_sourcedir $sources" \
    --define '_buildhost silen' --define 'use_source_date_epoch_as_buildtime 1' \
    --define 'clamp_mtime_to_source_date_epoch 1' "$1"
}
build_rpm "$spec"
tar --sort=name --mtime="@$SOURCE_DATE_EPOCH" --owner=0 --group=0 --numeric-owner -C .. -czf "$sources/installer.tar.gz" installer
install -m644 ../branding/plymouth/installer-pic.png "$sources/installer-pic.png"
build_rpm ../packages/silen-installer.spec

# Fetch the Cargo.lock-pinned crates before rpmbuild so RPM and SRPM builds
# both work offline. The project-local cache never uses the user's Cargo setup.
nocturne="$PWD/../desktop/nocturne-launcher"
stage=$(mktemp -d "$PWD/cache/nocturne-source.XXXXXXXX")
trap 'find "$stage" -depth -delete' EXIT
install -d "$stage/nocturne-launcher/.cargo"
cp -R "$nocturne"/{Cargo.toml,Cargo.lock,LICENSE,README.md,src} "$stage/nocturne-launcher/"
cd "$stage/nocturne-launcher"
CARGO_HOME="$sources/../nocturne-cargo" cargo vendor --locked vendor > .cargo/config.toml
cd - >/dev/null
tar --sort=name --mtime="@$SOURCE_DATE_EPOCH" --owner=0 --group=0 --numeric-owner \
    -C "$stage" -czf "$sources/nocturne-launcher.tar.gz" nocturne-launcher
build_rpm ../packages/nocturne-launcher.spec
