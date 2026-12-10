# Codex handoff

Updated 2026-12-10 after the basic SPK binary install milestone.

## Checkouts

- `/home/avren/SilenLinux`, `event-horizon`. Started at
  `4a9c2595`. The commit containing this handoff follows it.
- `/home/avren/spk`, `main`.
  `5198bd3b5f6fa48b1ce9a1cf7b6d2d244c8fe687` built, tested, and pushed as a
  normal fast-forward to `origin/main`. The writable scratch checkout used
  for development was `/tmp/silen-spk-work`.
- `/home/avren/packages`, `main`, `479e0ac`. The existing GNU Hello and
  zlib example recipes are unchanged. Neither was built in this milestone.
- `/home/avren/silen_fedora`, `3632d242810a35f51d5b8d37dc0bf6ae34d34e43`.
  Verified locally with `git rev-parse HEAD`. The read-only query
  `git ls-remote https://github.com/SilenLinux/silen_fedora.git refs/heads/main`
  returned the same hash. The archive was left untouched.

## SPK

SPK now checks `.spk` archives, verifies Ed25519-signed HTTPS repository
indexes, queries the newest advertised version, and installs and removes
binary packages in a dedicated directory passed as `--root`. Named
installs resolve dependencies using the verified index and cache verified
downloads. Local archive installs require their dependencies to be present
already. The current `info` command displays index metadata. The index
format, serial numbering and version comparison are in `spk/SPEC.md`.

The database is JSON under `var/lib/spk` inside the target. An exclusive
lock serializes operations. The journal and staged files share a filesystem
with the target. Install and remove use hard links for atomic file changes
and recover against the database generation. Modified files in `etc/` are
kept on removal. Unowned files block installs. Package-controlled paths are
currently limited to `usr/`, `etc/` and `boot/`, excluding `etc/spk`.
Special file types, modes requiring privileges, and mounted targets are
rejected. Normal operation assumes no out-of-band edits to the target
during a transaction.

The running host is Fedora-based Silen. It reports `ID=silen` and
`ID_LIKE=fedora`. SPK has no live-root mutation path. A developer must
explicitly choose a disposable root and prepare its marker as shown in the
SPK README. This marker is an opt-in for development roots. Decide how the
bootstrap should authenticate and identify an independent installed system
when implementing native system operations.

## Verification

Go was absent on the host. Downloaded Go 1.26.12 into `/tmp` using the
release index and matched the tarball against upstream SHA-256
`625e6b3f7170876645a980a9c5813c1bba8b3182ba2d06f002b8dcbb599b9f1f`.
The verified binary lives in `/tmp/silen-go-toolchain/go/bin/go`.
The dev container originally provided Go 1.24.4. SPK now needs Go 1.25 or
newer. The downloaded Go binary served development tests and is separate
from the future target Go bootstrap.

Ran the following in the scratch SPK checkout with
`GOCACHE=/tmp/silen-gocache`, `GOMODCACHE=/tmp/silen-gomod` and
`CGO_ENABLED=0`. After fetching the pinned modules, test and build used
`GOPROXY=off`.

```bash
go test -count=1 -v ./...
go vet ./...
GOOS=linux GOARCH=amd64 go build -trimpath -o /tmp/silen-spk .
file /tmp/silen-spk
git diff --check
```

All passed. The sandbox denied loopback sockets on the first full test run.
The approved rerun reached a local HTTPS listener and passed signed sync,
signature failure, rollback detection, dependency resolution, cache reuse,
wrong binary SHA-256 and lifecycle tests. Interrupted transactions were
tested by creating the interrupted disk states and invoking the normal CLI.
There was no simulated power loss. All install and removal tests used
temporary roots and test-generated binaries.

Ran the static executable on the host and piped it into the existing
`localhost/silen-dev:trixie` container for `--help` and `--version`.
The container had no host directory bind mounts and networking was disabled.
This was a standalone executable smoke test. No build was run on Fedora,
Arch, Debian or independent Silen.

## Next work

Start `spk build` with an archive writer and round-trip tests using the
existing SPK reader. Parse Bash recipe metadata inside an unprivileged,
rootless container. Plan local sources and checksum-verified downloads as
separate inputs. Keep recipes and generated files away from host
credentials. The official image under `ghcr.io/silenlinux/build` must come
from independent Silen and use an explicitly pinned verified digest.
The Debian development image is available for testing tools. It cannot
provide the official build environment.

The main build controller, bootstrap, kernel, installer and ISO remain at
the reviewed foundation. A full system upgrade and a repository publisher
are later phases. Complete the TTY milestone before integrating COSMIC.
Use disposable virtual disks for any boot and installer tests.
