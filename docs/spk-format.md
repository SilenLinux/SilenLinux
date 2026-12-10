# SPK format (draft)

The full draft is in the spk repo (`SPEC.md`). This is the short version.

## Package file

```text
package-version-release-x86_64.spk
├── metadata.toml
├── manifest.sha256
└── root/
    └── usr/
```

The `.spk` file is a zstd-compressed tar. `root/` mirrors the target
filesystem. `manifest.sha256` lists installed files and `metadata.toml`
describes the package.

The metadata fields are `name`, `version`, `release`, `architecture`,
`description`, `license`, `upstream_url`, `depends`, `build_depends` and
`installed_size`.

## Paths

```text
/etc/spk/              config
/etc/spk/repos.d/      repos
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
spk search PACKAGE
spk info PACKAGE
spk sync
spk update
spk build
```

## Status

Skeleton only. Package reading, writing, dependency handling and installs are
pending. Don't claim SPK works yet.
