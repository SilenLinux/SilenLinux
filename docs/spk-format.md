# SPK format (draft)

SPK installs binary packages. The format is documented in the SPK repo
(`SPEC.md`).

## Package file

```text
hello-2.12.1-1-x86_64.spk
├── metadata.toml
├── manifest.sha256
└── root/
    └── usr/
```

The `.spk` file is a zstd-compressed tar. `root/` mirrors the target filesystem.
`manifest.sha256` lists regular files and `metadata.toml` describes the package.

Keep metadata minimal: `name`, `version`, `release`, `architecture`,
`description`, `license`, `upstream_url`, `depends`, `build_depends` and
`installed_size`.

## Recipes

SPKBUILD recipes describe how to create a binary `.spk` package. They live in
the recipes repo. The rolling repository index lists binary packages.

## Repository index

The repository index is plain text. There is one record per package version,
with a blank line between records:

```bash
name="hello"
version="2.12.1"
release="1"
arch="x86_64"
depends="glibc"
filename="hello-2.12.1-1-x86_64.spk"
sha256="<binary package SHA-256>"
url="https://github.com/SilenLinux/packages/releases/download/..."
```

Rules:

- Fixed keys in the order shown above.
- One `key="value"` per line and no escapes.
- Values are literal text. No `$`, backticks, command substitution or shell
  expressions.
- `depends` is a space-separated list. It can be empty.
- `release` is a decimal integer, `arch` is `x86_64` and `sha256` is 64
  lowercase hex characters.
- Unknown or duplicate keys are errors.
- Index files are never sourced or passed to `eval`. SPK parses the values as
  literal strings.

The signed file includes an Ed25519 signature and a serial. SPK refuses an
invalid signature or a serial older than its cached index.

## Paths

```text
/etc/spk/              config
/etc/spk/repos.d/      repo definitions
/var/lib/spk/          installed state
/var/cache/spk/        package cache
/var/log/spk/          logs
```

## Commands

```bash
spk get PACKAGE
spk rm PACKAGE
spk ls
spk ls -a
spk sync
spk update
spk search PACKAGE
spk info PACKAGE
spk build
```

## Status

SPK reads and verifies packages, syncs and queries a configured signed index,
and installs and removes binaries in an explicit disposable root. Package
creation from a staged root is available through `spk pack`. Live installs
and upgrades are pending.
