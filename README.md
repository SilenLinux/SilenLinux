# Silen Linux

Silen is an independent rolling release Linux distro focused on simplicity.
It targets x86_64 PCs with UEFI.

From a checkout of the independent development branch, run:

```bash
./build.sh help
./build.sh spk
```

The build controller fetches the pinned SPK source if needed.

See the [development setup](docs/development-environment.md) for Go and the
rootless Podman image. Build the kernel with `./build.sh kernel` or compile
SPK with `./build.sh spk`. Build output goes in `out/`.

The independent base builds from source. The diagnostic ISO boots in QEMU
with OVMF. The release ISO is still in development.
For packages, see the [recipe repo](https://github.com/SilenLinux/packages).
For build details, see [docs/build.md](docs/build.md).
