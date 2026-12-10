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

Log in to the live console as `silen` with password `silen`. Run
`sudo spk ls` to see registered packages, `sudo spk get ./NAME.spk`
to install a local archive, and `sudo spk rm NAME` to remove it. Recipes
live in the [packages repo](https://github.com/SilenLinux/packages).
