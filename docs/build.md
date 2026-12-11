# Build Silen

Install GNU Make, Bash, Git, rootless Podman, curl, GnuPG with gpgv,
Python 3, tar, XZ, Zstandard, Coreutils and util-linux with flock. The
first build prepares the development container and compiles the independent
system. Later builds reuse valid artifacts. Set `JOBS=4` to choose the
number of compile jobs. The default uses available memory and CPU cores.

```bash
make iso
make kernel
make kernel VERSION=7.3.8
make kernel REBUILD=1
make bootstrap
make spk
make help
```

`make kernel` checks kernel.org for the latest stable version. `make iso`
reuses the selected version unless you set `VERSION`. Kernel and header
packages go in `out/packages/`. The builder verifies the upstream signature
and the cached packages. A new kernel package revision keeps the previous
archives available. The kernel release, module directory and headers all use
the same revision. The ISO and Dracut initramfs have their own cache checks.

`make clean` removes temporary build files and obsolete images. It keeps
the current ISO, source downloads, toolchain, binary packages and logs.
`make distclean` removes all of `out/`, including the reusable artifacts.

Run `make bootstrap STAGE=cross-cxx` to build the cross C++ compiler
and its target libraries. This toolchain is cached separately in
`out/work/bootstrap/cxx-tools/`.

The development image uses the pinned base in `config/Containerfile`. Its
tools compile the independent Silen sysroot. A future independent package
build image will use Silen libraries and tools. Use `make packages` with
a verified independent `SPK_BUILD_IMAGE` digest. The official image is
still pending.

## Boot in a VM

The ISO uses UEFI. Secure Boot signing is pending. With QEMU and OVMF
available, point `OVMF_CODE` and `OVMF_VARS` to the firmware and its
matching variable template. The test copies the template and attaches
the ISO without a hard disk.

```bash
(cd out/iso && sha256sum -c silen-linux-x86_64.iso.sha256)
python3 iso/test-live.py "$OVMF_CODE" "$OVMF_VARS"
```

Use `--usb` to test the same image as an emulated USB drive. Add
`--hello-package PATH` with a self-contained GNU Hello SPK archive
to check DHCP, HTTPS and the live package install and removal. Add
`--signed-repo` with OpenSSL available to test a temporary signed
repository and dependency installation. Boot logs are saved under
`out/logs/`.

Use `--graphics` to attach virtual DRM and HDA devices and check that
the running kernel detects them. Real GPU and audio hardware need
separate testing.
