# Packages

SPK installs binary packages. Run `spk verify ./NAME.spk` to check a local
archive and `doas spk get ./NAME.spk` to install it on Silen. `doas spk ls`
lists registered packages and `doas spk rm NAME` removes a package.
Live-session changes are temporary.

Silen has main and testing branches with separate signed metadata and shared
package archives. Main is the default. Run `spk branch` to see the active
branch and `doas spk branch testing` to switch. Run `doas spk sync` to
refresh the branch index before searching, installing or updating.
`doas spk get NAME --branch testing` uses that branch for a single
request. `doas spk update` upgrades packages from the synced active
branch. Kernel upgrades require a coordinated bootloader and initramfs
update.

The `core`, `extra` and `desktop` directories organize the package
recipes. SPK checks the Ed25519 signature on the index and the SHA-256
of the selected archive before installation.

See [SPK](https://github.com/SilenLinux/spk) for CLI usage and the archive
format. Contributors can build with `spk build` on x86_64 Linux using
rootless Podman and a verified independent Silen build image. The
[recipe guide](https://github.com/SilenLinux/packages/blob/main/docs/SPKBUILD.md)
describes the metadata, sources and build functions.

## Third-party applications

The shared selection in `config/compatibility.list` supplies libraries for
all desktop editions. Existing installations can use the following commands
with a client that accepts one package per request.

```sh
doas spk sync
doas spk get nspr
doas spk get nss
doas spk get libcups
doas spk get fuse2
```

With SPK 0.2.2, `doas spk get nspr nss libcups fuse2` resolves the same
set in one transaction. Use `spk search --exact nss` with that client.

| Package | Runtime files |
| --- | --- |
| nspr | libnspr4.so |
| nss | libnss3.so, libnssutil3.so, libsmime3.so |
| libcups | libcups.so.2 (client only) |
| fuse2 | libfuse.so.2 and `/usr/bin/fusermount`, alongside fuse3 |

AppImage type 2 mounts its payload through libfuse 2. That library must
call `/usr/bin/fusermount`, not `fusermount3`. The two helpers do not speak
the same protocol. fuse2 2.9.9-2 ships the fuse 2 helper. fuse3 keeps
`fusermount3`. SPK removes setuid bits, so `fuse.tmpfiles` restores them
on both helpers and `modules-load.d` loads the `fuse` module. `/dev/fuse`
must exist. Do not install gcompat or point the dynamic loader at it.
gcompat replaces the interpreter, so `/proc/self/exe` no longer names the
AppImage and the runtime reports that the file cannot be found, then
crashes. Type 1 images extract instead of mounting. They still fail the
same way if the interpreter is not the AppImage itself.

Confirm the publisher before running an AppImage. `--appimage-extract-and-run`
skips the mount when FUSE is unavailable. Keep the Electron sandbox
enabled. A successful link check does not prove the sandbox works.

### Local inference

`doas spk get llama.cpp` installs CPU builds of `llama-cli`,
`llama-completion` and `llama-server`. Supply a trusted local GGUF file.
For example, run `llama-server -m /path/to/model.gguf --host 127.0.0.1`.
No model or service is installed. This build has no Vulkan backend.
The optional `opencl-icd-loader` and `opencl-headers` packages provide
the API and headers. A device still needs a compatible vendor driver.

LM Studio distributes a Linux AppImage. Check its
[system requirements](https://lmstudio.ai/docs/app/system-requirements)
including AVX2 support for the default x64 runtime. Silen is outside the
published Ubuntu target. The Electron smoke test does not establish LM
Studio compatibility. Verify its own AppImage, renderer and inference
backend separately before relying on it.

### Hardware and package ownership

The BlueZ tools, PipeWire Bluetooth plugins and selected Intel, Realtek and
MediaTek firmware work together with the existing audio stack. The package
selection does not enable a second audio server or start a Bluetooth service.
Actual adapter support depends on the running kernel and firmware.

Keep SPK in charge of system files. Use Flatpak for optional desktop
applications and project-local environments for language dependencies.
Nix, Homebrew and container runtimes are outside the default installation.
Keep any independent store or prefix separate from SPK-managed files.
