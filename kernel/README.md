# kernel

Kernel build entry point.

## Commands

```bash
./kernel/silen-kbuild
./kernel/silen-kbuild latest
./kernel/silen-kbuild --version 6.12.0
./kernel/silen-kbuild clean
./kernel/silen-kbuild help
```

The default command and `latest` both mean the latest stable upstream kernel.
Release candidates are not selected automatically. `--version` can select a
specific version.

The build commands set up the workspace and then exit with a pending error.
`clean` only removes `out/work/kernel` after checking the path.

## Workspace

```text
out/work/kernel/
├── sources/    downloaded source archives
├── build/      configured and compiled tree
├── staging/    staged modules and files
├── packages/   generated .spk files
├── headers/    prepared headers
└── metadata/   versions, URLs, checksums and logs
```

## What Codex needs to add

- `discover_kernel_version`: resolve the latest stable version or an explicit one
- `download_source`: fetch the tarball and record its hash
- `verify_source_signature`: verify it, and fail closed
- `configure_kernel`: make a Silen config for UEFI, systemd, Wayland and PipeWire
- `compile_kernel`: build the kernel and modules
- `stage_modules`: install modules and module metadata
- `prepare_headers`: make headers for out-of-tree modules
- `package_spk`: build the kernel package
- `validate_build`: check files, modules and checksums

Don't emit a package before `validate_build` passes.
