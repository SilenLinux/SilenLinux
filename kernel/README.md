# kernel/

Kernel build entry point for Silen Linux 2.0.

## Commands

```bash
./kernel/silen-kbuild latest
./kernel/silen-kbuild stable
./kernel/silen-kbuild lts
./kernel/silen-kbuild --version 6.12.0
./kernel/silen-kbuild clean
./kernel/silen-kbuild help
```

`latest`, `stable`, `lts`, and `--version` currently initialize the workspace
and then exit with `kernel build implementation pending`. `clean` removes only
`out/work/kernel` after path verification.

## Workspace

```text
out/work/kernel/
├── sources/    downloaded and verified source archives
├── build/      configured/compiled kernel tree
├── staging/    staged modules and installed files
├── packages/   generated .spk packages
├── headers/    prepared kernel headers
└── metadata/   resolved versions, URLs, checksums, build logs
```

## Integration points (Codex)

- `discover_kernel_version` — resolve channel/version from pinned upstream data
- `download_source` — fetch and record the exact tarball URL and SHA-256
- `verify_source_signature` — verify signature/checksum, fail closed
- `configure_kernel` — Silen configuration (UEFI, systemd, Wayland, PipeWire)
- `compile_kernel` — build kernel and modules with the pinned toolchain
- `stage_modules` — install modules and generate module metadata
- `prepare_headers` — produce headers for out-of-tree modules
- `package_spk` — build a kernel `.spk` only after validation
- `validate_build` — validate artifacts, checksums, and module dependencies

Do not emit a package or claim success before `validate_build` passes.
