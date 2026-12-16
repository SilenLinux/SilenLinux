# Packages

SPK installs binary packages. Run `spk verify ./NAME.spk` to check a local
archive and `sudo spk get ./NAME.spk` to install it on Silen. `sudo spk ls`
lists registered packages and `sudo spk rm NAME` removes a package.
Live-session changes are temporary.

Silen has main and testing branches with separate signed metadata and shared
package archives. Main is the default. Run `spk branch` to see the active
branch and `sudo spk branch testing` to switch. Run `sudo spk sync` to
refresh the branch index before searching, installing or updating.
`sudo spk get NAME --branch testing` uses that branch for a single
request. `sudo spk update` upgrades packages from the synced active
branch. Kernel upgrades require a coordinated bootloader and initramfs
update.

The `core`, `extra` and `desktop` directories organize the package
recipes. SPK checks the Ed25519 signature on the index and the SHA-256
of the selected archive before installation.

See [SPK](https://github.com/SilenLinux/spk) for CLI usage and the archive
format. Contributors can build with `spk build` on x86_64 Linux using
rootless Podman and a verified independent Silen build image. The
[recipe guide](https://github.com/SilenLinux/packages/blob/main/docs/SPKBUILD.md)
describes the metadata, sources and build functions.
