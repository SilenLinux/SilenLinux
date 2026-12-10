# Codex handoff

Last updated: 2026-12-10. The style cleanup commit that contains this file is
the current tip on `event-horizon`.

## What we're building

Silen 2.0 "Event Horizon" is an independent rolling release for x86_64 UEFI
systems. The target stack is glibc, systemd, a merged `/usr`, Linux, GRUB,
dracut, NetworkManager, PipeWire/WirePlumber, Wayland, Mesa and COSMIC. Packages
use the native SPK format and SPKBUILD recipes. No Fedora or other distro
binaries go into the installed system.

OpenCode prepared the foundation. Codex owns the real bootstrap, kernel, SPK,
desktop and ISO work. Nothing is bootable until it has actually booted.

## Done

- The Fedora 1.x project is backed up at `/home/avren/silen_fedora` and in the
  private `SilenLinux/silen_fedora` GitHub repo.
- The backup passed `git fsck --full`, the HEAD and tree match, and the
  478-entry file manifest is identical before and after the move.
- The new repo is on the `event-horizon` branch. It keeps the old history but
  drops the Fedora implementation from the working tree.
- `build.sh` sets up `out/`, logs, checks tools, cleans safely and dispatches
  stages. Unfinished stages fail with a pending error.
- `kernel/silen-kbuild` handles `latest`, `stable`, `lts`, `--version VERSION`,
  `clean` and `help`. The build itself is a stub.
- The `spk` CMake project builds. The CLI parses commands and returns exit 3
  with `not implemented` for package operations.
- The `packages` repo has the SPKBUILD draft and two examples with real
  checksums. They have not been built in CI.
- `config/os-release` and `config/fastfetch/` hold the new branding.
- The Podman dev container builds and passed a smoke test.
- All four GitHub repos are pushed.
- The style cleanup is done. Comments were trimmed, docs rewritten in a more
  natural voice, and `AGENTS.md` was added to each primary repo.

## Not done

- Independent GCC/glibc bootstrap and a merged `/usr` rootfs
- Kernel download, signature check, config and build
- SPK get, remove, search, sync, update, build and transactions
- Package signing, repo indexes and binary releases
- COSMIC and desktop packaging
- UEFI ISO, installer and boot tests

## Paths

- `/home/avren/SilenLinux`: main repo, `event-horizon`
- `/home/avren/spk`: package manager
- `/home/avren/packages`: recipes
- `/home/avren/silen_fedora`: complete 1.x backup

## GitHub

- <https://github.com/SilenLinux/SilenLinux> (public, `main` is still Fedora 1.x)
- <https://github.com/SilenLinux/spk> (public)
- <https://github.com/SilenLinux/packages> (public)
- <https://github.com/SilenLinux/silen_fedora> (private backup)

## Commits

Before the style cleanup:

- Main repo `event-horizon`: `8bcf6b42c9be1389776c1ff1c23ff86052e34545`
  (`f756686c` started the foundation, `6e462da8` added container checks and
  handoff updates).
- `spk` `main`: `1435c6757937edf44fb12372f5f5d9c6151b9be9`
- `packages` `main`: `671f2de367b9b32c2090c210891d321c602d8229`
- Backup `main`: `3632d242810a35f51d5b8d37dc0bf6ae34d34e43`

The style cleanup commits on `event-horizon`, `spk` and `packages` come after
those. Use `git log -1` in each repo for the exact hashes.

## Backup

- Local: `/home/avren/silen_fedora` (824 MB with `.git`)
- Remote: private `SilenLinux/silen_fedora`, default branch `main`
- Branches: `main`, `Silen-Linux_gui`, `main-legacy-bash`
- Tags: `v1.0`, `v1.5`, `tar1.0`, `fedora-45-live-20261130`
- The backup passed fsck, a manifest comparison and a remote push check.

## Files

Main repo:

```text
.gitignore  AGENTS.md  README.md  STATUS.md  OPENCODE_HANDOFF.md  build.sh
bootstrap/{README.md,bootstrap.sh}
kernel/{README.md,silen-kbuild}
iso/{README.md,build-iso.sh}
config/os-release
config/fastfetch/{config.jsonc,fastfetch.txt}
config/container/Containerfile
docs/{architecture,build,development-environment,milestones,
      rolling-release,spk-format,spkbuild}.md
```

spk repo:

```text
AGENTS.md  CMakeLists.txt  README.md  SPEC.md  .gitignore
src/main.cpp
include/spk/version.hpp
tests/cli_smoke.sh
```

packages repo:

```text
AGENTS.md  README.md  CHANNELS.md  .gitignore
docs/SPKBUILD.md
core/zlib/SPKBUILD
extra/hello/SPKBUILD
desktop/README.md
```

## Commands run

```bash
git status / remote -v / branch -a / log / fsck
mv /home/avren/SilenLinux /home/avren/silen_fedora
gh repo create SilenLinux/silen_fedora --private
git push backup main Silen-Linux_gui main-legacy-bash --tags
git init -b main /home/avren/SilenLinux
git fetch /home/avren/silen_fedora main
git checkout -b event-horizon FETCH_HEAD
git rm -r .
bash -n build.sh bootstrap/bootstrap.sh kernel/silen-kbuild iso/build-iso.sh
./build.sh help
./build.sh kernel|bootstrap|packages|iso|all   # expected exit 1, pending
./build.sh clean
./kernel/silen-kbuild help|latest|--version 6.12.0|--version bad|clean
cmake -S . -B build -G Ninja && cmake --build build && ctest --test-dir build
sha256sum hello-2.12.1.tar.gz zlib-1.3.1.tar.gz
cmp <backup fastfetch files> <new config/fastfetch files>
sudo dnf -y install podman
podman build --build-arg USER_ID="$(id -u)" -t silen-dev:trixie \
  -f config/container/Containerfile config/container
gh repo create SilenLinux/spk --public
gh repo create SilenLinux/packages --public
git push -u origin event-horizon   # also main in spk and packages
```

## Tests that passed

- Backup manifest comparison and `git fsck --full`.
- Secret and large-file scan of the 1.x repo.
- `bash -n` on all Bash entry points.
- `build.sh help`: exit 0. Pending stages: exit 1 with clear messages.
  Unknown command: nonzero. `clean`: exit 0 and only touches `out/`.
- `silen-kbuild help`: exit 0. `latest` and `--version 6.12.0`: exit 1
  pending. Invalid version: rejected. `clean`: exit 0.
- SPK CMake build and CTest on the host and in the container.
- Container image build with Podman 6.2.1 and the pinned Debian digest.
- Fresh clones from GitHub re-passed the build help, pending kernel error, SPK
  CTest and generated-file checks.
- Fastfetch files match the 1.x copies byte for byte.
- Example checksums came from real downloads:
  `hello-2.12.1.tar.gz` is
  `8d99142afd92576f30b0cd7cb42a8dc6809998bc5d607d88761f512e26c7db20` and
  `zlib-1.3.1.tar.gz` is
  `9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23`.
- Style cleanup re-checked `bash -n`, `build.sh help`, the pending kernel
  error and the SPK CMake/CTest build.

## Tests that failed

- Pulling the 800 MB pack from GitHub into the new repo timed out after 300 s.
  I seeded the repo from the local backup instead. The base commit is the same
  as `origin/main`.
- Podman was missing at first. I installed Podman 6.2.1 from Fedora 45 and the
  container build passed.
- The first container SPK build reused a host `build/` dir and failed on the
  absolute-path mismatch. A clean build dir inside the container passed. This
  is noted in `docs/development-environment.md`.
- `./build.sh all` stops at the bootstrap pending error. That is expected.

## Known problems

- Nothing boots. There is no toolchain, kernel package, rootfs, ISO or working
  SPK.
- `main` is still the Fedora 1.x branch. `event-horizon` is the foundation
  branch and has not been merged.
- The Debian base digest is pinned, but package versions in the dev image are
  not locked and no Silen sources are pinned yet.
- The dev image is local only and has not been pushed to a registry.
- The style cleanup did not change any behavior. The pending stages still fail
  as before.

## Placeholders

- `bootstrap/bootstrap.sh`: logs tools, exits 1 with a pending error.
- `iso/build-iso.sh`: logs tools, exits 1 with a pending error.
- `kernel/silen-kbuild`: build paths exit 1 with a pending error.
- `build.sh packages`: exits 1 and needs a working `spk build`.
- `spk` package commands: exit 3 with `not implemented`.
- Example recipes: checksums are real, builds are untested.

None of these report success. No fake binaries, checksums, releases or
signatures exist.

## Decisions

- The 1.x workspace was moved to `/home/avren/silen_fedora` instead of copied.
  This kept all files and history without duplicating the 800 MB repo.
- New work lives on `event-horizon`, based on the old `main` history.
- `spk` and `packages` are sibling repos under `/home/avren`.
- The dev container uses Debian trixie. It is not the runtime base.
- `silen-kbuild` only selects a channel or version for now. It doesn't resolve,
  download or verify anything yet.
- Example recipes are marked as examples. Their checksums were checked by
  downloading the tarballs on 2026-12-10.
- Only the Fastfetch config and ASCII art were kept from 1.x.
- Style cleanup: comments are rare and short, docs sound human, em dashes are
  out, and `AGENTS.md` now carries these rules in all three repos.

## Style rules

`AGENTS.md` exists in `SilenLinux`, `spk` and `packages`. Future agents should
read it before editing. The short version:

- Comments only for non-obvious code, security or tricky logic.
- No banners or comments that restate the code.
- Docs use short, simple sentences and a casual voice.
- No em dashes, corporate wording or repeated info.
- Keep security details, checksums and technical limits intact.
- Prefer small scripts, clear names and predictable folders.
- Don't fake success. Pending work fails with a clear message.
- Don't claim bootable until a boot test has passed.

## Next task for Codex

Check the pushed branches and read `AGENTS.md`, `docs/architecture.md`,
`docs/milestones.md` and this file. Start M1: pin the source and toolchain
manifest and the container digest, then build the independent GCC/glibc
stage-0/stage-1 bootstrap in `bootstrap/`.

Don't start the ISO or claim bootability before a validated rootfs and a real
UEFI boot test exist.
