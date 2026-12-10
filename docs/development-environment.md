# Development environment

The host-independent development environment is a Podman container built from
`config/container/Containerfile`. It provides C/C++, Rust, Bash, CMake, Meson,
Ninja, Git, kernel build tools, and basic ISO/QEMU utilities.

**The container is only a development environment.** Its Debian packages must
never become part of the Silen runtime. Independent toolchain bootstrapping is
a separate, Codex-owned task.

## Status

- Built and smoke-tested on 2026-12-10 (Fedora 45 host, Podman 6.2.1).
- Local image: `localhost/silen-dev:trixie`, ID
  `532e2cd6927a33af2bd5dcd4cbbdcfea1ff64cb7e44de04f1550352c655f976d`.
- Base image is pinned to the Debian trixie-slim index digest in the
  Containerfile.
- Debian package versions are resolved at build time and are not locked in a
  manifest, so full reproducibility is **not** claimed.

## Build

```bash
podman build \
  --build-arg USER_ID="$(id -u)" \
  -t silen-dev:trixie \
  -f config/container/Containerfile \
  config/container
```

## Run

From the workspace directory that contains `SilenLinux/`, `spk/`, and
`packages/`:

```bash
podman run --rm -it \
  --userns=keep-id \
  --security-opt label=disable \
  -v "$PWD":/work \
  -w /work \
  silen-dev:trixie
```

`--security-opt label=disable` avoids relabeling the whole workspace when the
workspace lives under a home directory. On an SELinux host you can instead
mount only the three repositories with `:z`/`:Z` labels.

## Verified commands

```bash
cd SilenLinux && ./build.sh help
cd spk && cmake -S . -B build -G Ninja && cmake --build build
ctest --test-dir build --output-on-failure
```

The container provides GCC/G++ 14.2, Rust 1.85, CMake 3.31, Meson 1.7,
Ninja 1.12, Git 2.47, and kernel tools including bison, flex, bc, cpio, zstd,
and pahole.

## Notes and limits

- A `build/` directory created on the host is not reusable inside the
  container (different absolute paths). Remove it or use a separate build
  directory when switching environments.
- `qemu-system-x86` and OVMF are included so future ISO smoke tests can run
  under UEFI. No Silen boot test has passed.
- Do not install Fedora packages or copy the container's libraries into the
  Silen rootfs.
