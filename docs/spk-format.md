# SPK package format (draft)

The canonical draft lives in the sibling `spk` repository (`SPEC.md`). This is
a summary for the main project.

## Artifact

```text
package-version-release-x86_64.spk
├── metadata.toml
├── manifest.sha256
└── root/
    └── usr/
```

The `.spk` file is a Zstandard-compressed tar archive. `root/` mirrors the
target filesystem; `manifest.sha256` lists installed files; `metadata.toml`
describes the package.

## Metadata fields

`name`, `version`, `release`, `architecture`, `description`, `license`,
`upstream_url`, `depends`, `build_depends`, `installed_size`.

## Filesystem locations

```text
/etc/spk/              configuration
/etc/spk/repos.d/      repository definitions
/var/lib/spk/          installed package database/state
/var/cache/spk/        downloaded package cache
/var/log/spk/          operation logs
```

## Command interface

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

## Implementation state

Skeleton only. The CMake project and CLI stub exist, but package reading,
writing, dependency resolution, installation, and verification are pending
(Codex). Do not claim SPK works yet.
