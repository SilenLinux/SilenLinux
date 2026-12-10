# Rolling release

Silen is a rolling release. Packages keep moving. There is no fixed release
cycle.

## One repository

There is one official rolling package repository. There are no public testing
or stable channels.

Packages are organized into categories in the packages repo:

- `core/`: base system and libraries
- `extra/`: extra userland packages
- `desktop/`: COSMIC and desktop packages

Categories are for organization. They are not release channels.

New recipes are built and tested before they are published. A separate public
testing repository isn't required. The test result belongs in the commit or pull
request that promotes the package.

## Packages

Packages are named `name-version-release-x86_64.spk`. `release` goes up when we
rebuild the same upstream version. Dependencies live in `metadata.toml`.

Installs and updates use binary packages. Contributors use Bash SPKBUILD
recipes to produce binaries. The project publishes its own builds in GitHub
Releases and keeps source recipes in the packages repo.

The repository index is generated as plain text. It is parsed as literal data
and never sourced or evaluated. SPK verifies an Ed25519 signature before it
uses the index and checks the signed hash of any binary it downloads.

## Updates

1. Build and test the package.
2. Save source checksums and a build manifest.
3. Publish the binary to GitHub Releases.
4. Publish one signed index with a higher serial after every binary is available.
5. Keep old metadata so a rollback is possible.

Signing keys, mirrors, snapshots and retention are still open. We don't claim
reproducible builds yet.

No releases exist yet.
