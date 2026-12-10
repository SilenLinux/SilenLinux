# Bootstrap

The bootstrap builds a merged `/usr` root filesystem from upstream sources.
Its cross tools run inside the rootless development container.

```bash
./build.sh bootstrap cross-binutils
./build.sh bootstrap cross-gcc
./build.sh bootstrap cross-glibc
./build.sh bootstrap cross-userland
./build.sh bootstrap cross-systemd
./build.sh bootstrap
```

The cross tools target `x86_64-silen-linux-gnu`. The glibc stage uses the API
headers from a verified kernel header package. Build the kernel first before
starting the glibc stage.

The toolchain and sysroot go in `out/work/bootstrap/`. The default bootstrap
also builds util-linux, systemd, libxcrypt and Shadow and assembles the
independent filesystem in `out/rootfs/`. It stages locked accounts.
The live image still needs its matching dracut initramfs.
