# Rolling-release strategy

Silen Linux 2.0 “Event Horizon” is a rolling release. There is one product
version (`2.0`) with continuous package updates; the codename stays
`event-horizon`.

## Channels

The `packages` repository defines two channels:

| Channel | Purpose |
| --- | --- |
| `testing` | New or updated recipes after local build and smoke tests |
| `stable` | Recipes promoted from testing after validation |

Promotion is deliberate and recorded. Binary packages will be published as
GitHub Releases; no binary releases or repository signatures are created until
the build and signing pipeline exists.

## Package versioning

- SPK package file: `name-version-release-x86_64.spk`.
- `release` increments for rebuilds of the same upstream version.
- Dependencies are declared explicitly in `metadata.toml` and SPKBUILD.
- Kernel channels (`latest`, `stable`, `lts`) select build sources; they are
  not the same thing as user-facing package channels.

## Update policy (proposed)

1. Build and verify in `testing`.
2. Record source checksums and a build manifest.
3. Promote to `stable` and publish checksummed artifacts.
4. Keep enough metadata for rollback to a previous package release.

Snapshot/rollback policy, signing keys, mirrors, and retention rules are still
open decisions. Reproducibility is not claimed until container and source pins
are verified.

## Release notes

No releases exist yet. Do not upload placeholder binaries or claim bootability.
