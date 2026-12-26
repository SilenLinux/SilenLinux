#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
die() { printf 'packages: %s\n' "$*" >&2; exit 1; }

build_spk() {
    local go="${GO:-go}" expected toolchain key scratch
    expected="$(git -C "$project" ls-files --stage -- spk | awk '$1 == "160000" {print $2}')"
    [[ -n "$expected" ]] || die "missing SPK submodule pin"
    if [[ ! -f "$project/spk/go.mod" ]]; then
        git -C "$project" submodule update --init -- spk
    fi
    mkdir -p "$out/work/go-cache" "$out/work/go-mod"
    local -a runner=(env "GOCACHE=$out/work/go-cache" "GOMODCACHE=$out/work/go-mod" CGO_ENABLED=0 GOOS=linux GOARCH=amd64 GOAMD64=v1 GOFLAGS= GOENV=off "$go")
    local output=
    if ! command -v "$go" >/dev/null; then
        runner=(podman run --rm --pull=never --cap-drop=ALL --security-opt no-new-privileges
            --security-opt label=disable --userns=keep-id --user "$(id -u):$(id -g)"
            -v "$project/spk:/spk:ro" -v "$out/work:/output:rw" -w /spk
            --env GOCACHE=/output/go-cache --env GOMODCACHE=/output/go-mod
            --env CGO_ENABLED=0 --env GOOS=linux --env GOARCH=amd64 --env GOAMD64=v1 "$SILEN_DEV_IMAGE" go)
        output=/output/
    fi
    cd -- "$project/spk"
    toolchain="$("${runner[@]}" version)"
    key="$(printf '%s\n' "$expected" "$toolchain" 'linux/amd64/v1 static -trimpath -buildvcs=false' | sha256sum | cut -d' ' -f1)"
    if [[ -x "$out/work/spk" && -f "$out/cache/spk.sha256" &&
          "$(cat "$out/cache/spk.sha256")" == "$(printf '%s\n' "$key"; sha256sum < "$out/work/spk")" ]]; then
        printf 'Using SPK %s\n' "${expected:0:12}"
        return
    fi
    [[ "$(git -C "$project/spk" rev-parse HEAD)" == "$expected" ]] ||
        die "SPK revision differs from the pin. Run git submodule update -- spk."
    [[ -z "$(git -C "$project/spk" status --porcelain --untracked-files=normal)" ]] ||
        die "SPK submodule has local changes"
    printf 'Building SPK %s\n' "${expected:0:12}"
    scratch="$(mktemp -d "$out/work/spk-build-XXXXXXXX")"
    if [[ -n "$output" ]]; then output="$output${scratch##*/}"; else output="$scratch"; fi
    "${runner[@]}" build -buildvcs=false -trimpath -o "$output/spk" .
    "$scratch/spk" --version
    { printf '%s\n' "$key"; sha256sum < "$scratch/spk"; } > "$scratch/sha256"
    mv -T -- "$scratch/spk" "$out/work/spk"
    mv -T -- "$scratch/sha256" "$out/cache/spk.sha256"
    rmdir -- "$scratch"
}

build_packages() {
    local image="${SPK_BUILD_IMAGE:-}" revision repo scratch recipe directory name stamp key archive
    local -a record archives recipes
    local -A names=()
    [[ "$image" =~ ^ghcr\.io/silenlinux/build@sha256:[0-9a-f]{64}$ ]] ||
        die "set SPK_BUILD_IMAGE to a verified Silen build image digest"
    read -r revision < "$project/config/packages-revision"
    [[ "$revision" =~ ^[0-9a-f]{40}$ ]] || die "invalid packages revision"
    repo="$out/cache/recipes.git"
    if [[ ! -d "$repo" ]]; then git init --quiet --bare "$repo"; fi
    if ! git --git-dir="$repo" cat-file -e "$revision^{commit}" 2>/dev/null; then
        git --git-dir="$repo" fetch --no-tags --depth=1 https://github.com/SilenLinux/packages.git "$revision"
    fi
    mapfile -t recipes < <(git --git-dir="$repo" ls-tree -r --name-only "$revision" |
        awk '/^(core|extra|desktop)\/[^/]+\/SPKBUILD$/')
    ((${#recipes[@]} > 0)) || die "no recipes found at $revision"
    for recipe in "${recipes[@]}"; do
        directory="${recipe%/SPKBUILD}"
        name="${directory##*/}"
        [[ "$name" =~ ^[a-z0-9][a-z0-9+_.-]*$ ]] || die "invalid package directory $directory"
        [[ -z "${names[$name]:-}" ]] || die "duplicate package $name"
        names[$name]=1
    done
    install -d "$out/cache/package-stamps"
    scratch="$(mktemp -d "$out/work/package-recipes-XXXXXXXX")"
    mkdir "$scratch/tmp"
    trap 'printf "Package build files: %s\n" "$scratch" >&2' ERR
    shopt -s nullglob
    for recipe in "${recipes[@]}"; do
        directory="${recipe%/SPKBUILD}"
        name="${directory##*/}"
        stamp="$out/cache/package-stamps/$name"
        key="$( { git --git-dir="$repo" rev-parse "$revision:$directory"; printf '%s\n' "$image"; sha256sum < "$out/work/spk"; } |
            sha256sum | cut -d' ' -f1)"
        if [[ -f "$stamp" ]]; then
            mapfile -t record < "$stamp"
            archive="${record[1]:-}"
            if [[ "${record[0]:-}" == "$key" && "$archive" == "$name"-*-x86_64.spk && "$archive" != */* &&
                  -f "$out/packages/$archive" && "${record[2]:-}" == "$(sha256sum < "$out/packages/$archive")" ]] &&
                "$out/work/spk" verify "$out/packages/$archive"; then
                printf 'Using %s\n' "$archive"
                continue
            fi
        fi
        git --git-dir="$repo" archive "$revision" "$directory" | tar -xf - -C "$scratch"
        (cd -- "$scratch/$directory"; TMPDIR="$scratch/tmp" "$out/work/spk" build)
        archives=("$scratch/$directory/"*.spk)
        ((${#archives[@]} == 1)) || die "expected one archive for $name in $scratch"
        archive="${archives[0]##*/}"
        [[ "$archive" == "$name"-*-x86_64.spk ]] || die "unexpected archive $archive"
        "$out/work/spk" verify "${archives[0]}"
        { printf '%s\n' "$key" "$archive"; sha256sum < "${archives[0]}"; } > "$scratch/stamp"
        mv -T -- "${archives[0]}" "$out/packages/$archive"
        mv -T -- "$scratch/stamp" "$stamp"
    done
    rm -rf -- "$scratch"
}

build_local_fonts() {
    local image="${SPK_BUILD_IMAGE:-}" scratch recipe directory name stamp key archive
    local -a record archives recipes
    local -A names=()
    [[ "$image" =~ ^ghcr\.io/silenlinux/build@sha256:[0-9a-f]{64}$ ]] ||
        die "set SPK_BUILD_IMAGE to a verified Silen build image digest"
    install -d "$out/cache/package-stamps"
    scratch="$(mktemp -d "$out/work/local-recipes-XXXXXXXX")"
    mkdir "$scratch/tmp"
    trap 'printf "Local font build files: %s\n" "$scratch" >&2' ERR
    shopt -s nullglob
    recipes=( "$project"/local-recipes/fonts/*/SPKBUILD )
    ((${#recipes[@]})) || { rm -rf -- "$scratch"; return 0; }
    for recipe in "${recipes[@]}"; do
        directory="$(dirname "$recipe")"
        name="${directory##*/}"
        [[ "$name" =~ ^[a-z0-9][a-z0-9+_.-]*$ ]] || die "invalid local package directory $directory"
        [[ -z "${names[$name]:-}" ]] || die "duplicate local package $name"
        names[$name]=1
        stamp="$out/cache/package-stamps/$name"
        key="$( {
            cd "$directory" || exit 1
            find . -type f -print0 | sort -z | xargs -0 sha256sum
            printf '%s\n' "$image" "$(sha256sum < "$out/work/spk")"
        } | sha256sum | cut -d' ' -f1)"
        if [[ -f "$stamp" ]]; then
            mapfile -t record < "$stamp"
            archive="${record[1]:-}"
            if [[ "${record[0]:-}" == "$key" && "$archive" == "$name"-*-x86_64.spk && "$archive" != */* &&
                  -f "$out/packages/$archive" && "${record[2]:-}" == "$(sha256sum < "$out/packages/$archive")" ]] &&
                "$out/work/spk" verify "$out/packages/$archive"; then
                printf 'Using %s\n' "$archive"
                continue
            fi
        fi
        rm -rf -- "$scratch/$name"
        mkdir -p "$scratch/$name"
        cp -a "$directory/." "$scratch/$name/"
        (cd -- "$scratch/$name"; TMPDIR="$scratch/tmp" "$out/work/spk" build)
        archives=("$scratch/$name/"*.spk)
        ((${#archives[@]} == 1)) || die "expected one archive for $name in $scratch"
        archive="${archives[0]##*/}"
        [[ "$archive" == "$name"-*-x86_64.spk ]] || die "unexpected archive $archive"
        "$out/work/spk" verify "${archives[0]}"
        { printf '%s\n' "$key" "$archive"; sha256sum < "${archives[0]}"; } > "$scratch/stamp"
        mv -T -- "${archives[0]}" "$out/packages/$archive"
        mv -T -- "$scratch/stamp" "$stamp"
    done
    rm -rf -- "$scratch"
}

case "$1" in
    spk) build_spk ;;
    packages) build_packages; build_local_fonts ;;
    *) die "unknown command $1" ;;
esac
