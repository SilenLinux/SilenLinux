# OPENCODE_HANDOFF — Silen Linux 2.0 “Event Horizon”

Last updated: 2026-12-10 (foundation complete and pushed; this handoff update is
the latest commit on `event-horizon`, see `git log` for the exact tip)

## Overall objective

Replace the Fedora-based Silen Linux 1.x prototype with an independent,
rolling-release Silen Linux 2.0 “Event Horizon” distribution:

- x86_64, UEFI only, glibc, systemd, Linux kernel, GRUB, dracut
- NetworkManager, PipeWire, WirePlumber, Wayland, Mesa, COSMIC desktop
- Native SPK package manager and SPKBUILD recipes
- Merged `/usr`, no Fedora or other distribution binary packages in the
  installed system
- Repositories: SilenLinux (orchestration/build), spk, packages,
  silen_fedora (archived 1.x backup)

OpenCode's job is foundation preparation only. Codex continues the complex
implementation (toolchain bootstrap, kernel build, ISO, SPK internals, COSMIC
packaging). Do not claim anything is bootable until it has actually booted.

## Completed tasks

1. Located the Fedora-based project at `/home/avren/SilenLinux`
   (clean tree, branch `main`, origin `https://github.com/SilenLinux/SilenLinux`).
2. Inspected remotes, branches (`main`, `Silen-Linux_gui`, `main-legacy-bash`),
   tags (`v1.0`, `v1.5`, `tar1.0`, `fedora-45-live-20261130`), and found no
   uncommitted changes and no stashes.
3. Scanned tracked content for private keys/tokens and for files over GitHub's
   100 MB limit: clean. Largest tracked file is 8.3 MB.
4. Moved the original workspace to `/home/avren/silen_fedora` (preserves every
   file and the complete Git history; nothing was deleted).
5. Verified the backup: clean working tree, `git fsck --full` exit 0, HEAD
   `3632d242810a35f51d5b8d37dc0bf6ae34d34e43`, tree
   `3fa94c9dff5dee2957cdb25452ba99c66c21a7c4`, tracked-file manifest 478
   entries and identical before/after the move.
6. Created private GitHub repository
   `https://github.com/SilenLinux/silen_fedora` (default branch `main`) and
   pushed branches `main`, `Silen-Linux_gui`, `main-legacy-bash` plus all four
   tags. No credentials or keys are present in the repository.
7. Created the clean development repository at `/home/avren/SilenLinux` with
   origin `https://github.com/SilenLinux/SilenLinux`, based on the existing
   Fedora history, on a new dedicated branch `event-horizon`. All Fedora 1.x
   files were removed from the new branch's working tree; history is preserved.
8. Created the main project skeleton:
   `bootstrap/`, `kernel/`, `iso/`, `config/`, `docs/`, `out/`, `build.sh`,
   `.gitignore`, `README.md`, `STATUS.md`, and this handoff.
9. Implemented `build.sh` with argument parsing, project path resolution,
   output initialization, per-run logging, required/optional tool checks,
   safe `out/`-only cleanup, and dispatch. All unimplemented stages exit 1 with
   an explicit “implementation pending” error.
10. Implemented `kernel/silen-kbuild` skeleton: `latest`, `stable`, `lts`,
    `--version VERSION`, `clean`, `help`; workspace initialization, logging,
    version validation, safe cleanup, and documented integration-point
    functions. Build commands fail pending; no kernel package is produced.
11. Added `config/container/Containerfile` (Debian trixie, non-root `dev`
    user) with C/C++, Rust, Bash, CMake, Meson, Ninja, Git, kernel, ISO, and
    QEMU/OVMF tools. Installed Podman on the host, pinned the Debian
    trixie-slim index digest, built the image, and verified `build.sh help`
    plus a clean SPK CMake build/CTest inside the container.
    `docs/development-environment.md` documents build/run and the mount
    caveat for SELinux hosts.
12. Added the `spk` repository skeleton: CMake project, C++20 CLI stub,
    `SPEC.md`, CLI smoke test, README, `.gitignore`. Commands parse correctly
    and return exit code 3 (`not implemented`) for package operations.
13. Added the `packages` repository draft: SPKBUILD spec, `CHANNELS.md`,
    category layout, and two labelled example recipes (`hello`, `zlib`) with
    SHA-256 values computed from actual downloads on 2026-12-10. Recipes have
    not been built in CI.
14. Migrated the Fastfetch config and ASCII art byte-for-byte into
    `config/fastfetch/`; added the fresh `config/os-release` with no `ID_LIKE`
    and no Fedora branding.
15. Added concise docs: architecture, build interface, development
    environment, rolling-release strategy, milestones, SPK format summary,
    SPKBUILD summary.
16. Committed and pushed the main foundation:
    `event-horizon` at `f756686c4c86a57245be9ae492c9d8d30a646441`.
17. Created public GitHub repositories `SilenLinux/spk` and
    `SilenLinux/packages`; pushed `spk` `main` at
    `1435c6757937edf44fb12372f5f5d9c6151b9be9` and `packages` `main` at
    `671f2de367b9b32c2090c210891d321c602d8229`.
18. Verified all remote refs with `git ls-remote`; updated the `SilenLinux`
    repository description to distinguish Fedora 1.x `main` from the
    independent `event-horizon` branch.

## Partially completed tasks

- None in the foundation scope. Complex implementation is intentionally left
  to Codex. The Debian package versions inside the development image are not
  yet locked, and no Silen sources are pinned yet.

## Remaining tasks (foundation scope)

- None. This handoff/status update is the final foundation commit; only
  documentation changed after the verified foundation commit.
- Codex begins with milestone M1 (pinned source/toolchain manifest and
  independent bootstrap). See “Exact next task for Codex”.

## Exact local paths

| Path | Purpose |
| --- | --- |
| `/home/avren/SilenLinux` | Main project repo, branch `event-horizon` |
| `/home/avren/spk` | Native package manager repo (not yet pushed) |
| `/home/avren/packages` | Package recipes repo (not yet pushed) |
| `/home/avren/silen_fedora` | Complete Fedora 1.x backup (also on GitHub) |

## GitHub repositories

| Repository | Visibility | Status |
| --- | --- | --- |
| https://github.com/SilenLinux/SilenLinux | public | `event-horizon` pushed; `main` still Fedora 1.x |
| https://github.com/SilenLinux/silen_fedora | private | Backup pushed; default branch `main` |
| https://github.com/SilenLinux/spk | public | `main` pushed |
| https://github.com/SilenLinux/packages | public | `main` pushed |

## Current branches and commits

- Backup repo: `main` at `3632d242810a35f51d5b8d37dc0bf6ae34d34e43`;
  additional pushed branches `Silen-Linux_gui`, `main-legacy-bash`; four tags.
- New main repo: `event-horizon` foundation commit
  `f756686c4c86a57245be9ae492c9d8d30a646441`, based on `main`
  (`3632d242810a35f51d5b8d37dc0bf6ae34d34e43`). Verified foundation +
  container/handoff tip: `6e462da8a705a14d77727fd3277f9300898e694f`. The
  commit containing this metadata revision is the latest tip.
- `spk`: `main` at `1435c6757937edf44fb12372f5f5d9c6151b9be9`.
- `packages`: `main` at `671f2de367b9b32c2090c210891d321c602d8229`.
- All remote heads verified with `git ls-remote` after push.

## Backup location and verification

- Local: `/home/avren/silen_fedora` (824 MB including `.git`).
- Remote: `https://github.com/SilenLinux/silen_fedora` (private, default
  branch `main`).
- Verified by `git fsck --full`, identical HEAD/tree/manifest, clean status,
  and successful remote push of all branches and tags.

## Files created or modified

Main repo (`/home/avren/SilenLinux`):

```text
.gitignore  README.md  STATUS.md  OPENCODE_HANDOFF.md  build.sh
bootstrap/{README.md,bootstrap.sh}
kernel/{README.md,silen-kbuild}
iso/{README.md,build-iso.sh}
config/os-release
config/fastfetch/{config.jsonc,fastfetch.txt}
config/container/Containerfile
docs/{architecture,build,development-environment,milestones,
      rolling-release,spk-format,spkbuild}.md
```

SPK repo (`/home/avren/spk`):

```text
CMakeLists.txt  README.md  SPEC.md  .gitignore
src/main.cpp
include/spk/version.hpp
tests/cli_smoke.sh
```

Packages repo (`/home/avren/packages`):

```text
README.md  CHANNELS.md  .gitignore
docs/SPKBUILD.md
core/zlib/SPKBUILD
extra/hello/SPKBUILD
desktop/README.md
```

All Fedora 1.x tracked files are staged as deletions on `event-horizon`; the
only preserved Fedora-era assets are the Fastfetch configuration and ASCII art.

## Commands already executed (abridged)

```bash
git -C /home/avren/SilenLinux status/remote -v/branch -a/log/tag
git -C /home/avren/SilenLinux fsck --full   # on backup after move
mv /home/avren/SilenLinux /home/avren/silen_fedora
gh repo create SilenLinux/silen_fedora --private
git -C /home/avren/silen_fedora push backup main \
  refs/remotes/origin/Silen-Linux_gui:refs/heads/Silen-Linux_gui \
  refs/remotes/origin/main-legacy-bash:refs/heads/main-legacy-bash --tags
git init -b main /home/avren/SilenLinux
git -C /home/avren/SilenLinux fetch /home/avren/silen_fedora main
git -C /home/avren/SilenLinux checkout -b event-horizon FETCH_HEAD
git -C /home/avren/SilenLinux rm -r .
bash -n build.sh bootstrap/bootstrap.sh kernel/silen-kbuild iso/build-iso.sh \
  spk/tests/cli_smoke.sh
./build.sh help
./build.sh kernel|bootstrap|packages|iso|all   # expected exit 1, pending
./build.sh clean                               # exit 0, out/ only
./kernel/silen-kbuild help|latest|--version 6.12.0|--version bad|clean
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release   # in spk/
cmake --build build
ctest --test-dir build --output-on-failure
sha256sum hello-2.12.1.tar.gz zlib-1.3.1.tar.gz
cmp <backup fastfetch files> <new config/fastfetch files>
sudo dnf -y install podman
podman build --build-arg USER_ID="$(id -u)" -t silen-dev:trixie \
  -f config/container/Containerfile config/container
podman run --rm --security-opt label=disable --userns=keep-id \
  -v /home/avren/SilenLinux:/work/SilenLinux:z ... ./build.sh help
git init -b main  # in spk/ and packages/
git commit ...    # foundation commits
gh repo create SilenLinux/spk --public
gh repo create SilenLinux/packages --public
git push -u origin main                       # spk, packages
git push -u origin event-horizon              # SilenLinux
gh repo edit SilenLinux/SilenLinux --description ...
```

## Successful tests

- Backup manifest comparison: pass.
- `git fsck --full` on backup: pass.
- Private backup repo push: pass (3 branches, 4 tags).
- Secret/large-file scan of the Fedora repo: pass.
- `bash -n` on all Bash entry points: pass.
- `build.sh help`: exit 0. Pending stages: exit 1 with explicit pending
  messages. Unknown command: nonzero. `build.sh clean`: exit 0 and only
  recreates `out/` subdirectories.
- `silen-kbuild help`: exit 0; `latest`/`--version 6.12.0`: exit 1 pending;
  invalid version: rejected; `clean`: exit 0.
- SPK CMake configure/build: pass with host GCC 16.2.1.
- SPK CTest CLI smoke test: pass on the host and inside the container (help/
  version 0, pending 3, unknown 2).
- Development container: Podman 6.2.1 build pass with the pinned Debian
  trixie-slim digest; image ID
  `532e2cd6927a33af2bd5dcd4cbbdcfea1ff64cb7e44de04f1550352c655f976d`. GCC/G++
  14.2, Rust 1.85, CMake 3.31, Meson 1.7, Ninja 1.12, Git 2.47, bison, flex,
  bc, cpio, zstd, and pahole are present.
- GitHub push verification: `git ls-remote` matches the local heads for
  `SilenLinux` (`event-horizon`), `spk`, `packages`, and `silen_fedora`.
- Fresh shallow clones from GitHub were tested: `SilenLinux` `build.sh help`
  passes, `build.sh kernel` returns the explicit pending error, branding
  assets exist, and no generated files are tracked. The cloned `spk` builds
  and passes CTest; the cloned `packages` recipes contain the verified
  checksums.
- Fastfetch config and ASCII art byte-for-byte comparison: pass.
- Example source checksums computed from real downloads:
  `hello-2.12.1.tar.gz` =
  `8d99142afd92576f30b0cd7cb42a8dc6809998bc5d607d88761f512e26c7db20`,
  `zlib-1.3.1.tar.gz` =
  `9a93b2b7dfdac77ceba5a558a580e74667dd6fede4585b91eefb60f03b72df23`.

## Failed tests / workarounds

- Fetching the 800 MB pack from GitHub into the new repo exceeded the 300 s
  command timeout (partial pack only). Workaround: seeded the new repository
  from the verified local backup at `/home/avren/silen_fedora`. The resulting
  base commit is identical to `origin/main`. No data was lost.
- Podman was absent initially; it was installed from Fedora 45 repositories
  (Podman 6.2.1) and the container was then built and tested successfully.
- The first container-side SPK build reused a host-generated `build/`
  directory and failed on the absolute-path mismatch. A clean build directory
  inside the container passed; this limitation is documented in
  `docs/development-environment.md`.
- `./build.sh all` correctly stops at the bootstrap pending error; this is
  expected, not a regression.

## Known problems

- Nothing is bootable yet; no toolchain, kernel, rootfs, ISO, or working SPK.
- `main` currently remains the Fedora 1.x branch; `event-horizon` is the new
  foundation branch. No merge or default-branch change has been made.
- The development image base digest is pinned, but Debian package versions
  inside it are resolved at build time; no package lockfile exists yet.
- No Silen source archives or toolchain components are pinned yet.
- The container image is local only; it has not been pushed to a registry.

## Placeholder implementations

These fail explicitly and must not be mistaken for working features:

| Placeholder | Behavior |
| --- | --- |
| `bootstrap/bootstrap.sh` | Logs tools, exits 1 “bootstrap implementation pending” |
| `iso/build-iso.sh` | Logs tools, exits 1 “ISO implementation pending” |
| `kernel/silen-kbuild` build paths | Initializes workspace then exits 1 pending |
| `build.sh packages` | Exits 1; requires a future `spk build` |
| `spk` package commands | Exit 3 “not implemented”; no file operations |
| Example recipes | Checksums verified by download; builds not tested |

No placeholder reports success. No fake binaries, checksums, releases, or
signatures exist.

## Decisions made

- The Fedora 1.x workspace was moved (not copied) to `silen_fedora`, which is
  both the local backup and the pushed private archive; this avoids deleting
  the original and avoids duplicating an 800 MB object store.
- New independent work uses a dedicated branch `event-horizon` based on the
  existing `main` history. `main` remains the Fedora 1.x branch for now.
- `spk` and `packages` are sibling repositories under `/home/avren`, matching
  the requested workspace layout.
- The development container uses Debian trixie and is explicitly not the
  runtime base. Its base index digest is pinned in the Containerfile; the
  built image was verified locally but not published.
- `silen-kbuild` selects kernel sources by channel/version but does not yet do
  discovery or verification; source verification is a hard requirement before
  any build.
- Example recipes are labelled, checksum-verified on 2026-12-10, and not
  claimed to be CI-tested.
- No Fedora installer, DNF configuration, or package scripts were carried
  forward; only Fastfetch config/ASCII art and `os-release` branding are new or
  migrated.

## Exact next task for Codex

First verify the pushed foundation (`event-horizon`, `spk`, `packages`) and
read `docs/architecture.md`, `docs/milestones.md`, and this handoff. Then start
milestone M1: create a pinned source/toolchain manifest and container digest
record, followed by the independent GCC/glibc stage-0/stage-1 bootstrap in
`bootstrap/`. Do not start ISO assembly or claim bootability before a validated
rootfs and an actual UEFI boot test exist.
