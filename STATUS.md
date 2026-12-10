# Status

Last updated: 2026-12-10

The foundation has been revised for the final Silen architecture. Nothing boots
yet. No ISO, rootfs, installer or working package manager exists.

## Done

- Fedora 1.x is backed up locally and in the private `silen_fedora` repo. The
  backup passed `git fsck` and the file list matches the original.
- The main repo has a build controller with bootstrap, kernel, packages,
  installer and ISO stages. Unfinished stages fail with a clear error.
- `kernel/silen-kbuild` defaults to the latest stable kernel, supports explicit
  versions and removes the old stable/lts commands. The build is still a stub.
- `installer/` has a README, planned Qt6 features and a pending build stage.
- SPK is now a small Go CLI. The old C++/CMake skeleton was removed and stays
  in Git history. Package commands report pending and exit 3.
- The packages repo has one rolling repository model. The old channels file is
  removed. Binary packages will go to GitHub Releases.
- The repository index format is documented as strict plain text. Indexes are
  never sourced or evaluated.
- Docs and specs now describe the final stack, ext4, UEFI, the Go SPK and the
  Qt6 installer.
- The Podman dev container includes Go, Qt6 and the existing C/C++ tools. It
  builds and passed a smoke test.
- `AGENTS.md` in all three repos reflects the new architecture and style.

## Not done

- Independent GCC and glibc bootstrap, plus a merged `/usr` rootfs
- Kernel download, verification, configuration and build
- SPK package handling, dependency resolution, source builds and sync
- Repository index generation, signing and verification
- COSMIC and desktop packaging
- Qt6 installer implementation
- UEFI ISO, installation and boot testing

## Checked

- `bash -n` passes for all shell entry points and example recipes.
- `build.sh help` and `clean` work. Pending stages exit non-zero.
- The installer stage fails with a pending error and produces no binary.
- `silen-kbuild` defaults to latest stable, rejects the old `stable` command,
  handles explicit versions and cleans only its workspace.
- Go `gofmt`, build and `go vet` pass in the container.
- The Go CLI returns the expected exit codes and pending messages.
- The container image rebuilds with Go 1.24.4 and Qt 6.8.2.
- No generated files are tracked.

## Next

Codex starts with the pinned toolchain and source manifest, then the bootstrap.
After that comes SPK package handling and the kernel pipeline. See
[OPENCODE_HANDOFF.md](OPENCODE_HANDOFF.md) for paths, commits and details.
