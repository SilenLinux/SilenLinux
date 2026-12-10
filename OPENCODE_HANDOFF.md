# OpenCode foundation handoff

For the latest work and development order, see [CODEX_HANDOFF.md](CODEX_HANDOFF.md).

Last updated: 2026-12-10. The architecture revision is complete. The commit that
contains this file is the current tip on `event-horizon`.

## Current state

The foundation now matches the final Silen architecture. Nothing boots yet and
no real implementation exists. Codex owns the bootstrap, kernel, SPK, installer,
desktop and ISO work.

## Final architecture

- Independent Linux distribution, rolling release
- x86_64 only, UEFI only
- systemd, glibc, Bash and a merged `/usr`
- ext4 as the default filesystem
- latest stable Linux kernel, with explicit version selection
- GRUB and dracut
- NetworkManager, PipeWire, WirePlumber, Mesa and Wayland
- COSMIC desktop
- graphical Qt6 installer written in C++
- basic usable desktop installation
- native Go package manager named SPK
- binary packages and source builds
- automatic dependency resolution
- one official rolling package repository

The installed system must not rely on Fedora or another distribution.

## Release naming

Permanent files say Silen Linux or Silen. `config/os-release` is the only
release-specific config and keeps the 2.0 / Event Horizon values. The branch
stays `event-horizon`; it is not a release identifier. Announcements and
historical notes may use the release name.

Do not rename the branch or rewrite history.

## Completed in this revision

- Main docs and specs now describe the final stack.
- The build controller has bootstrap, kernel, packages, installer and ISO
  stages. It creates and cleans `out/installer/`.
- `kernel/silen-kbuild` defaults to the latest stable kernel. Release
  candidates are not selected automatically. Explicit versions still work.
- The old `stable` and `lts` kernel commands are removed.
- `installer/` has a README, the planned Qt6 features and a pending build stage.
  It detects cmake, ninja, pkg-config and Qt6 without claiming to build.
- SPK is now a small Go CLI with `main.go` and `go.mod`. It uses only the
  standard library. Package commands report pending and exit 3.
- SPK `SPEC.md` documents the package archive, metadata, manifest and strict
  repository index format.
- Repository indexes are plain text, generated with Bash and parsed as literal
  values. They are never sourced or evaluated.
- The packages repo now describes one official rolling repository. The old
  testing/stable channel file is gone and the three folders are only categories.
- Binary packages will go to GitHub Releases. Source recipes stay in the
  packages repo.
- The dev container was rebuilt with Go 1.24.4 and Qt 6.8.2. The local image is
  `localhost/silen-dev:trixie` with ID
  `0caab3b0e98e3f5114116a044125fae9923b0568ca4b6136a19e2651f4d55de5`.
- C and C++ compilers, CMake and Ninja stay because the distro and Qt6
  installer need them. No container package was needed only by the old SPK.
- All three `AGENTS.md` files carry the new architecture and style rules.

## Removed obsolete files

Removed from SPK and kept in Git history:

- `CMakeLists.txt`
- `src/main.cpp`
- `include/spk/version.hpp`
- `tests/cli_smoke.sh`

Removed from packages and kept in Git history:

- `CHANNELS.md`

The old C++ tree was only a CLI skeleton. It had no package logic to preserve.

## Incomplete

- Independent GCC/glibc bootstrap and a merged `/usr` base rootfs
- Kernel source discovery, signature check, configuration and build
- Go SPK package reading, writing, install, remove, query and dependencies
- Repository index generation, sync, signing and verification
- SPKBUILD source build pipeline and binary package generation
- COSMIC, Wayland, Mesa, PipeWire and NetworkManager packaging
- Qt6 installer implementation
- UEFI ISO and a real boot test

## Repos, branches and commits

- `/home/avren/SilenLinux`, branch `event-horizon`
  - Base before this revision: `441c66e8`
  - Revision commit: the commit that contains this file
- `/home/avren/spk`, branch `main`
  - Revision commit: `5c18de9`
- `/home/avren/packages`, branch `main`
  - Revision commit: `479e0ac`
- `/home/avren/silen_fedora`, backup, do not touch
  - `main`: `3632d242810a35f51d5b8d37dc0bf6ae34d34e43`

Use `git log -1` in each repo for the exact pushed hash.

## Key paths

```text
SilenLinux/
├── bootstrap/
├── kernel/{README.md,silen-kbuild}
├── installer/{README.md,build-installer.sh}
├── iso/
├── config/{os-release,container/Containerfile,fastfetch/}
├── docs/
├── build.sh
├── README.md
├── STATUS.md
└── OPENCODE_HANDOFF.md
```

SPK has `main.go`, `go.mod`, `README.md`, `SPEC.md` and `AGENTS.md`. The
packages repo has `core/`, `extra/`, `desktop/`, `docs/SPKBUILD.md` and its
README and AGENTS files.

## Tests that passed

- `bash -n` on all shell entry points and example recipes.
- `build.sh help`: exit 0. Pending bootstrap, packages, installer and ISO
  stages: exit 1 with clear messages. `clean`: exit 0 and only touches `out/`.
- `silen-kbuild` with no args and `latest`: latest stable selection, then exit
  1 pending. `--version 6.12.0`: pending. Invalid version: rejected. `stable`:
  rejected as an unknown command. `clean`: exit 0.
- Installer stage in the container found cmake, ninja, pkg-config and Qt6, then
  exited 1 with `installer implementation pending`. No binary was produced.
- Go `gofmt`, `go build`, `go vet` and `go test ./...` pass in the container.
- Go CLI exit codes: help/version/no args 0; missing or extra args 2; pending
  package commands 3; unknown command 2. Pending and version text checked.
- Container image rebuilt and checked: Go 1.24.4, Qt 6.8.2, CMake 3.31.6,
  Rust 1.85.1, GCC 14.2.
- Local Markdown links, code fences and `git diff --check` pass.
- No generated files are tracked. The SPK build output stays under `out/`.

## Known limits

- Nothing boots.
- The main branch is still the Fedora 1.x branch. `event-horizon` is the
  foundation branch and has not been merged.
- The dev image is local and not pushed to a registry. Package versions inside
  it are not locked.
- No package, index, release or signature exists.
- Release-specific values live in `config/os-release`. The handoff mentions the
  current branch and historical names. `AGENTS.md` only states the naming rule.

## Decisions

- SPK uses Go and the standard library. No frameworks or extra files.
- `.spk` packages are zstd-compressed tar archives with `metadata.toml`,
  `manifest.sha256` and `root/`.
- Repository indexes are strict key/value text, one record per package version,
  fixed key order, no escapes and no shell execution.
- There is one rolling repository. Package folders are categories.
- The kernel builder defaults to the latest stable upstream release.
- The installer is Qt6 and C++. Only the directory and pending integration
  exist for now.
- The dev container keeps C/C++, CMake and Ninja for the distro and installer.
- Only Fastfetch config and assets were reused from the old Fedora tree.

## Next task for Codex

Read `AGENTS.md`, `docs/architecture.md`, `docs/milestones.md`, `spk/SPEC.md`
and this file. Start M1: pin the source and toolchain manifest and the container
digest, then build the independent GCC/glibc stage-0/stage-1 bootstrap in
`bootstrap/`.

After the base rootfs exists, implement SPK in Go starting with the literal
index parser and `.spk` archive checks. Then do the kernel pipeline.

Don't claim bootable until a UEFI boot test passes. Don't use Fedora packages in
the installed system. Never source or evaluate repository indexes.
