# Silen Linux

Silen is an independent rolling release Linux distro focused on simplicity.
It targets x86_64 PCs with UEFI.

```bash
git clone --recurse-submodules https://github.com/SilenLinux/SilenLinux.git
cd SilenLinux
make iso
```

See the [build guide](docs/build.md) for host requirements and the
[ISO notes](iso/README.md) for the current build status. A successful build
writes the image and its SHA-256 checksum to `out/iso/`.

SPK installs binary packages. Use `spk ls` to see what's installed,
`spk sync` to refresh a configured repository, and `spk get NAME` and
`spk rm NAME` to manage packages. Recipes live in the
[packages repo](https://github.com/SilenLinux/packages).
