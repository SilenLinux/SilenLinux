# Kernel

`./build.sh kernel` builds the latest stable kernel reported by kernel.org.
Use `./build.sh kernel --version VERSION` for a specific stable version.

The build needs the rootless Podman image from
[the development setup](../docs/development-environment.md), Go, curl, GnuPG,
Python and xz. Set `JOBS` to change the number of compile jobs. The
configuration in `kernel/config` targets the first x86_64 UEFI test system.

The builder verifies the source signature against a pinned kernel.org key
before extraction. It writes and checks the kernel and header packages
under `out/packages/`. It keeps cached downloads under `out/work/kernel/`
and logs under `out/logs/`. A failed build keeps its working directory.
Set `SILEN_KEEP_WORK=1` to retain the working directory on success as well.

`./build.sh kernel clean` clears the kernel workspace and its source cache.
