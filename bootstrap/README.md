# Bootstrap

The bootstrap builds a merged `/usr` root filesystem from upstream sources.
Its cross tools run inside the rootless development container.

```bash
./build.sh bootstrap cross-binutils
./build.sh bootstrap cross-gcc
./build.sh bootstrap cross-glibc
./build.sh bootstrap cross-userland
```

The cross tools target `x86_64-silen-linux-gnu`. The glibc stage uses the API
headers from a verified kernel header package. Build the kernel first before
starting the glibc stage.

The userland stage adds Bash and Coreutils to the sysroot. The toolchain and
sysroot go in `out/work/bootstrap/`. The full runtime
assembly is pending, so `./build.sh bootstrap` does not produce a live root.
