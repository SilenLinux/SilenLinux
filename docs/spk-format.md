# SPK format (draft)

SPK is Silen's native package manager. It's written in Go and supports binary
and source packages. The full draft is in the SPK repo (`SPEC.md`). This is the
short version.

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

## Source packages

Source packages are built from Bash SPKBUILD recipes. The result is a binary
`.spk` package. Both kinds are stored together in one rolling repository.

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
sha256="8d99142afd92576f30b0cd7cb42a8dc6809998bc5d607d88761f512e26c7db20"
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

Index signing is planned. Until then, don't treat an index as trusted.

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

Skeleton only. Package reading, writing, dependency handling, repository sync
and installs are pending. Don't claim SPK works yet.
