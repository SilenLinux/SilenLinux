# Build

Use the [development setup](development-environment.md) for rootless Podman.
Build products, logs and source caches go under `out/`.

```bash
./build.sh spk
./build.sh kernel
./build.sh bootstrap cross-binutils
./build.sh iso smoke
```

`spk` compiles the pinned submodule and initializes it if needed. Set `GO`
to a Go executable or use the Go toolchain in the development image.

`kernel` builds the latest stable kernel and its headers from verified upstream
sources. Use `--version VERSION` for another stable release. Set `JOBS` for
parallel jobs and `SILEN_KEEP_WORK=1` to keep successful kernel work directories.

`bootstrap` builds Binutils, GCC and a glibc sysroot with Bash and
Coreutils. The full runtime assembly is pending. See [the bootstrap notes](../bootstrap/README.md).

`packages` needs the sibling packages repo and a verified independent
`SPK_BUILD_IMAGE` digest. The official build image is pending.

`iso smoke` builds and runs a diagnostic kernel ISO in QEMU with OVMF.
The live ISO also needs the independent root filesystem and its matching dracut
initramfs. See [the ISO notes](../iso/README.md).

`all` runs kernel, bootstrap, packages and ISO in order. `clean` removes
generated files under `out/`.
