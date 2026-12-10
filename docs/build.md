# Build

`build.sh` is a dispatcher. It sets up `out/`, writes a log, checks a few tools
and runs the stage script. Stages that aren't written yet exit with a pending
error.

## Commands

```bash
./build.sh bootstrap
./build.sh kernel [args]
./build.sh packages
./build.sh installer
./build.sh iso
./build.sh all
./build.sh clean
./build.sh help
```

The build stages aren't written yet. Only help, clean, the kernel argument
parser and the installer tool check work.

- `bootstrap` runs `bootstrap/bootstrap.sh`
- `kernel` runs `kernel/silen-kbuild` and defaults to the latest stable kernel
- `packages` needs a working `spk build`, which doesn't exist yet
- `installer` runs `installer/build-installer.sh`
- `iso` runs `iso/build-iso.sh`
- `all` runs the stages in order and stops at the first failure
- `clean` removes only the generated dirs under `out/`

## Output

```text
out/work/       scratch builds and kernel work
out/rootfs/     base rootfs
out/packages/   .spk files and repository index
out/installer/  installer build files
out/iso/        images and manifests
out/logs/       logs
```

Don't commit anything under `out/`.

## Safety

Logs go to `out/logs`. Missing required tools stop the build. Missing optional
tools print a warning with a container hint.

No stage reports success unless it did the work. `clean` resolves paths first
and refuses anything outside `out/`. `silen-kbuild clean` only removes
`out/work/kernel`.

The container setup is in
[development-environment.md](development-environment.md). Don't use the
container distro as the Silen runtime.
