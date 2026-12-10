# Rolling release

Silen 2.0 is a rolling release. The version stays 2.0 and the codename stays
`event-horizon`. Packages keep moving.

## Channels

The packages repo has `testing` and `stable`. New recipes go to testing first.
They move to stable after a real build and a recorded check. Binary packages
will go to GitHub Releases when the build and signing pipeline exists. We don't
publish fake releases or signatures.

## Versions

Packages are named `name-version-release-x86_64.spk`. `release` goes up when we
rebuild the same upstream version. Dependencies live in `metadata.toml` and
SPKBUILD.

Kernel channels `latest`, `stable` and `lts` are build choices, not user package
channels.

## Updates

1. Build and test in `testing`.
2. Save source checksums and a build manifest.
3. Move to `stable` and publish checksummed files.
4. Keep old metadata so a rollback is possible.

Snapshots, signing keys, mirrors and retention are still open. We don't claim
reproducible builds yet.

No releases exist yet.
