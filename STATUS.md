# Status

Last updated: 2026-12-10

**Phase:** foundation preparation (OpenCode) → implementation handoff (Codex)

**Bootable:** no. Nothing has booted. No ISO or installed system exists.

| Area | State | Notes |
| --- | --- | --- |
| Fedora 1.x backup | Done | `/home/avren/silen_fedora`; private GitHub repo; fsck verified |
| Independent repo | Done (foundation branch) | `SilenLinux` branch `event-horizon` |
| Build controller | Skeleton | `build.sh`; stages fail with “implementation pending” |
| Bootstrap | Pending | Stub only; no rootfs |
| Kernel builder | Skeleton | `silen-kbuild` parses args/logs/cleans; build pending |
| ISO | Pending | Stub only; no image |
| SPK package manager | Skeleton | CLI stub and CMake project; no package logic |
| Package recipes | Draft | SPKBUILD spec and examples; not built in CI |
| Branding | Done | `os-release`, Fastfetch config, ASCII art migrated |
| Development container | Built and smoke-tested | Debian trixie base digest pinned; image ID recorded in handoff |
| Reproducibility | Partially pinned | Base digest pinned; Debian packages and sources not fully locked |
| GitHub repositories | Pushed | `event-horizon`; `spk` and `packages` `main`; private backup |

## Verified locally

- Fedora backup: clean tree, `git fsck --full` passes, HEAD
  `3632d242810a35f51d5b8d37dc0bf6ae34d34e43`, identical tree manifest.
- Private backup push: 3 branches and 4 tags.
- Fastfetch files copied byte-for-byte from the 1.x tree.
- `build.sh` help/clean and pending-stage failure behavior; `silen-kbuild`
  argument parsing and cleanup; SPK CMake build and CLI CTest on the host and
  inside the Podman container.
- Development container built successfully with Podman 6.2.1 and the pinned
  Debian trixie-slim digest.
- GitHub pushes verified with `git ls-remote` for all four repositories.
- Fresh shallow clones from GitHub re-passed `build.sh help`, the pending
  kernel error, the SPK build/CTest, and generated-file checks.

## Not implemented

- Independent GCC/glibc bootstrap and merged-`/usr` rootfs
- Kernel discovery, source verification, configuration, compilation
- SPK get/remove/search/sync/build/update and transaction handling
- Binary package distribution, repository signing, and channels content
- COSMIC and desktop packaging
- UEFI ISO generation, installer, and boot testing

## Next

Codex should start with the pinned toolchain/source manifest and the bootstrap
stage, then SPK package reading/writing, then the kernel pipeline. See
`OPENCODE_HANDOFF.md` for exact commits, paths, and the next task.
