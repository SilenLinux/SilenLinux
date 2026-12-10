# Status

Last updated: 2026-12-10

We're between the foundation and the real implementation. Nothing boots yet.
No ISO, rootfs or working package manager exists.

## Done

- Fedora 1.x is backed up locally and in the private `silen_fedora` repo. The
  backup passed `git fsck` and the file list matches the original.
- The new repo is set up on the `event-horizon` branch.
- `build.sh` handles paths, logs, tool checks, safe cleanup and dispatch.
  Unfinished stages exit with a clear error.
- `kernel/silen-kbuild` parses `latest`, `stable`, `lts`, `--version` and
  `clean`. The build itself is still a stub.
- The SPK CLI skeleton builds with CMake and parses commands. Package
  operations return `not implemented`.
- The packages repo has the SPKBUILD draft and two example recipes with real
  checksums. They haven't been built in CI.
- Branding is in `config/os-release` and `config/fastfetch/`.
- The Podman dev container builds and passed a smoke test.
- All four GitHub repos are pushed.

## Not done

- Independent GCC and glibc bootstrap, plus a merged `/usr` rootfs
- Kernel download, verification, configuration and build
- SPK get, remove, search, sync, update, build and transactions
- Package signing, repo indexes and binary releases
- COSMIC and desktop packaging
- UEFI ISO, installer and boot testing

## Checked

- `build.sh help` and `clean` work.
- Every unfinished build stage exits non-zero with a pending message.
- `silen-kbuild` argument parsing and cleanup work.
- The SPK CMake build and CLI test pass on the host and in the container.
- Fresh clones from GitHub re-passed the same checks.
- No generated files are tracked.

## Next

Codex starts with the pinned toolchain and source manifest, then the bootstrap.
After that comes SPK package handling and the kernel pipeline. See
[OPENCODE_HANDOFF.md](OPENCODE_HANDOFF.md) for paths, commits and details.
