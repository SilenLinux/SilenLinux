# Status

Last updated 2026-12-10.

Silen has a basic SPK implementation for binary packages in disposable roots.
The independent root filesystem and boot pipeline are pending. No ISO has
booted.

## Verified

- The build repo, SPK and packages matched the OpenCode handoff at the start.
  The local Fedora archive and its private GitHub backup both resolved to
  `3632d242810a35f51d5b8d37dc0bf6ae34d34e43`. Both were checked read-only.
- SPK reads Zstandard tar packages and checks metadata, paths and SHA-256
  manifests. It syncs signed indexes over HTTPS and rejects invalid signatures
  and rollbacks against the cached serial.
- In an explicit development root, SPK installs and removes local packages
  and resolves repository dependencies. Tests exercise cycles, conflicts,
  reverse dependencies, essential-package protection, edited configuration
  files and recovery from interrupted transaction states.
- The standalone Linux amd64 executable built with CGO disabled. `file`
  identified it as statically linked. Help and version ran on the current
  Fedora-based Silen host and in the local Debian trixie container.
- SPK commit `5198bd3b5f6fa48b1ce9a1cf7b6d2d244c8fe687` was pushed to the
  existing `main` branch in the SPK repo.

## Pending

- Package creation, signed standalone releases, the official independent
  build image and rootless SPKBUILD tests. Cross-distro package building is
  unverified. Arch and independent Silen have no test result.
- Live-root package operations, full upgrades, installed upgrade-time config
  handling, broader filesystem metadata and complete repository publishing.
- Independent toolchain and root filesystem, kernel, dracut and UEFI TTY boot.
- COSMIC, the Qt6 installer and the complete live ISO.

The next phase is SPKBUILD package creation. See
[CODEX_HANDOFF.md](CODEX_HANDOFF.md) for the exact commands, design limits and
next work.
