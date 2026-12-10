# Build interface

`build.sh` is a safe dispatcher, not an implementation. It resolves project
paths, initializes the output tree, logs every run, checks basic tools, and
dispatches to component scripts. Unimplemented stages exit non-zero with an
explicit “implementation pending” message.

## Commands

| Command | Current behavior |
| --- | --- |
| `./build.sh bootstrap` | Dispatches to `bootstrap/bootstrap.sh`, which fails pending |
| `./build.sh kernel [args]` | Dispatches to `kernel/silen-kbuild` (default `latest`), which fails pending |
| `./build.sh packages` | Fails pending; requires a future SPK `build` command |
| `./build.sh iso` | Dispatches to `iso/build-iso.sh`, which fails pending |
| `./build.sh all` | Runs bootstrap → kernel → packages → iso, stopping at first failure |
| `./build.sh clean` | Removes only verified directories under `out/` |
| `./build.sh help` | Prints usage |

## Output tree

```text
out/
├── work/       scratch builds (kernel workspace under work/kernel)
├── rootfs/     assembled base rootfs
├── packages/   generated .spk packages
├── iso/        generated images and manifests
└── logs/       build and component logs
```

These directories are generated and must not be committed.

## Logging and errors

- Each invocation writes a timestamped log under `out/logs/`.
- Missing required host tools produce a clear error.
- Missing optional tools produce a warning and a container hint.
- No stage returns success unless it actually completed its work.
- `all` stops at the first failing stage.

## Cleanup safety

`./build.sh clean` resolves `out/` with `realpath`, refuses unexpected paths,
and only deletes `out/work`, `out/rootfs`, `out/packages`, `out/iso`, and
`out/logs`. `silen-kbuild clean` only deletes `out/work/kernel` after the same
style of path verification. Neither command touches the host outside the
workspace.

## Container

Build and enter the Podman environment described in
[development-environment.md](development-environment.md). Do not use the
container's distribution as the Silen runtime base.
