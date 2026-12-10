# Development environment

The host-independent development environment is a Podman container built from
`config/container/Containerfile`. It provides C/C++, Rust, Bash, CMake, Meson,
Ninja, Git, kernel build tools, and basic ISO/QEMU utilities.

**The container is only a development environment.** Its Debian packages must
never become part of the Silen runtime. Independent toolchain bootstrapping is
a separate, Codex-owned task.

## Build

```bash
podman build \
  --build-arg USER_ID="$(id -u)" \
  -t silen-dev:trixie \
  -f config/container/Containerfile \
  config/container
```

## Run

From the workspace root (the directory containing `SilenLinux/`, `spk/`, and
`packages/`):

```bash
podman run --rm -it \
  --userns=keep-id \
  -v "$PWD":/work:Z \
  -w /work \
  silen-dev:trixie
```

Then build with:

```bash
cd SilenLinux
./build.sh help
./build.sh kernel
```

## Notes and limits

- The base image is referenced by tag, not digest. Reproducibility is **not**
  claimed until the image digest and all source pins are recorded.
- Toolchain versions are whatever the base distribution provides. A pinned
  toolchain manifest will replace this for real builds.
- `qemu-system-x86` and OVMF are included so future ISO smoke tests can run
  under UEFI. No boot test has passed yet.
- Do not install Fedora packages or copy the container's libraries into the
  Silen rootfs.
