# Build

Install GNU Make, rootless Podman, Git, curl, GnuPG (including gpgv), XZ,
Python 3, tar, Coreutils and util-linux (for flock). Rootless Podman must
already work for your user. The live build creates the default development
image if it is missing. See the [development setup](development-environment.md).
Build products, logs and source caches go under `out/`.

```bash
./build.sh spk
./build.sh kernel
./build.sh bootstrap cross-binutils
make iso
```

`spk` compiles the pinned submodule and initializes it if needed. Set `GO`
to a Go executable or use the Go toolchain in the development image.

`kernel` builds the latest stable kernel and its headers from verified upstream
sources. Use `--version VERSION` for another stable release. Set `JOBS` for
parallel jobs and `SILEN_KEEP_WORK=1` to keep successful kernel work directories.

`bootstrap` builds the cross toolchain and assembles the independent
systemd root in `out/rootfs/`. See [the bootstrap notes](../bootstrap/README.md).

`packages` needs the sibling packages repo and a verified independent
`SPK_BUILD_IMAGE` digest. The official build image is pending.

`make iso` uses the independent root and asks Dracut to generate its initramfs
for the selected kernel. See the [ISO notes](../iso/README.md) for runtime
dependencies still in development.

`./build.sh clean` removes generated files under `out/`.
