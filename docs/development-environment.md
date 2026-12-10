# Development environment

The dev environment is a Podman container built from
`config/container/Containerfile`. It has C/C++, Rust, Bash, CMake, Meson, Ninja,
Git, kernel tools and some ISO/QEMU tools.

This container is only for building. Its Debian packages must never become part
of Silen.

## Status

Built and smoke-tested on 2026-12-10 on Fedora 45 with Podman 6.2.1. The local
image is `localhost/silen-dev:trixie` with ID
`532e2cd6927a33af2bd5dcd4cbbdcfea1ff64cb7e44de04f1550352c655f976d`.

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
cd spk && cmake -S . -B build -G Ninja && cmake --build build
ctest --test-dir build --output-on-failure
```

The image has GCC/G++ 14.2, Rust 1.85, CMake 3.31, Meson 1.7, Ninja 1.12,
Git 2.47, bison, flex, bc, cpio, zstd and pahole.

## Notes

- A `build/` dir made on the host doesn't work inside the container because
  the absolute paths differ. Remove it or use a separate build dir.
- QEMU and OVMF are there for future UEFI smoke tests. No Silen boot test has
  passed.
- Don't install Fedora packages or copy the container libraries into the Silen
  rootfs.
