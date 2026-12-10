# Milestones

Work in this order. A checked development build or a generated image is only
part of the verification.

1. Verify the existing foundation and Fedora backup.
2. Implement the Go SPK package manager and test binary operations on a
   disposable root.
3. Build binary packages from SPKBUILD in rootless Podman. Test local and
   downloaded sources. Use the independent image once the bootstrap provides it.
4. Pin and verify upstream sources, then build the independent toolchain.
5. Assemble and validate the merged `/usr` root filesystem.
6. Build and verify kernel and kernel header packages.
7. Boot the independent system to a TTY under QEMU and OVMF. Test login,
   networking, branding and installing and removing a real package.
8. Complete the signed rolling repository, safe publication and full upgrades.
9. Package and test COSMIC and the graphical stack.
10. Build and test the Qt6 installer on disposable virtual disks.
11. Build and boot the full live ISO, then verify installation from it.
12. Finish contributor documentation and deployment preparation.

See [STATUS.md](../STATUS.md) for progress and [CODEX_HANDOFF.md](../CODEX_HANDOFF.md)
for the current work.
