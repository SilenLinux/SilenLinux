# Packages

SPK installs binary packages. Run `spk verify ./NAME.spk` to check a local
archive and `sudo spk get ./NAME.spk` to install it on Silen. `sudo spk ls`
lists registered packages and `sudo spk rm NAME` removes a package. The
live image registers the glibc runtime, kernel and firmware. Other base
packages still need inventory. Live-session changes are temporary.

Silen uses one rolling package repository. `core`, `extra` and `desktop`
organize the [source recipes](https://github.com/SilenLinux/packages).
Published binaries will have hashes recorded in signed repository
metadata. SPK parses the index as data and verifies its Ed25519 signature
before using it. `spk index` checks published assets over HTTPS before
signing the index. The official repository and full system upgrades are
still pending.

See [SPK](https://github.com/SilenLinux/spk) for CLI usage and the archive
format. Contributors can build with `spk build` on x86_64 Linux using
rootless Podman and a verified independent Silen build image. The
[recipe guide](https://github.com/SilenLinux/packages/blob/main/docs/SPKBUILD.md)
describes the metadata, sources and build functions.
