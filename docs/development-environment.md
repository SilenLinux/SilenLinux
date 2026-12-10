# Development environment

The dev environment is a Podman container built from
`config/container/Containerfile`. It has C/C++, Rust, Go, Bash, CMake, Meson,
Ninja, Git, kernel tools, Qt6 development files and some ISO/QEMU tools.

This is a development container. Its Debian packages must never become part
of Silen. The planned official package build image will be built from the
independent Silen root filesystem.

## Status

Built and smoke-tested on 2026-12-10 on Fedora 45 with Podman 6.2.1. The local
image is `localhost/silen-dev:trixie` with ID
`0caab3b0e98e3f5114116a044125fae9923b0568ca4b6136a19e2651f4d55de5`.

The Debian base digest is pinned in the Containerfile. Package versions inside
the image are not locked, so this isn't fully reproducible yet.

## Build

```bash
podman build \
  --build-arg USER_ID="$(id -u)" \
  -t silen-dev:trixie \
  -f config/container/Containerfile \
  config/container
```

## Run

Run this from the workspace folder that has `SilenLinux/`, `spk/` and
`packages/`:

```bash
podman run --rm -it \
  --userns=keep-id \
  --security-opt label=disable \
  -v "$PWD":/work \
  -w /work \
  silen-dev:trixie
```

`--security-opt label=disable` stops Podman from relabeling the whole home
directory. On SELinux systems you can also mount only the repos with `:z` or
`:Z`.

## Quick check

```bash
cd SilenLinux && ./build.sh help
cd ../spk && mkdir -p out && CGO_ENABLED=0 go build -o out/spk . && go test ./...
pkg-config --modversion Qt6Core
```

SPK needs Go 1.25 or newer. The existing image can use Go's automatic toolchain
download if enabled and online, or an explicitly supplied newer toolchain.

The image has GCC/G++ 14.2, Rust 1.85, Go 1.24.4, Qt 6.8.2, CMake 3.31,
Meson 1.7, Ninja 1.12, Git 2.47, bison, flex, bc, cpio, zstd and pahole.

## Notes

- C and C++ compilers stay because the distro and the Qt6 installer need them.
- CMake and Ninja stay for the installer and other native projects. SPK itself
  is Go and uses the standard Go build.
- QEMU and OVMF are there for future UEFI smoke tests. No Silen boot test has
  passed.
- Don't install Fedora packages or copy the container libraries into the Silen
  rootfs.
