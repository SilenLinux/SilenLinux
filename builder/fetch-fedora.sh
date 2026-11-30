#!/usr/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p cache/{fedora45,metadata} output
mapfile -t packages < <(awk '{sub(/\.rpm$/, "", $2); print $2}' config/fedora45.sha256)
dnf5 --releasever=45 --setopt=reposdir=/usr/share/dnf5/repos.d \
    --setopt=cachedir="$PWD/cache/metadata" --setopt=logdir="$PWD/output" \
    --repo=fedora download --destdir="$PWD/cache/fedora45" "${packages[@]}"
