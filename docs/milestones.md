# Milestones

Milestones are ordered. A later milestone does not start until the previous
exit criteria are actually met and recorded.

| ID | Milestone | Exit criteria | State |
| --- | --- | --- | --- |
| M0 | Foundation | Repositories, build controller, specs, branding, backup, handoff | In progress (this handoff) |
| M1 | Pinned toolchain | Source manifest, container digest, stage-0/1 compiler | Not started |
| M2 | Base rootfs | glibc, systemd, merged `/usr`, no foreign packages, validation report | Not started |
| M3 | Kernel | Pinned source, verified signature, config, modules, headers, SPK package | Not started |
| M4 | SPK | Read/write `.spk`, metadata, manifest verification, install/remove/query | Not started |
| M5 | Desktop | COSMIC, Wayland, Mesa, PipeWire/WirePlumber, NetworkManager integration | Not started |
| M6 | ISO + installer | UEFI-only image boots under OVMF; installer completes a real install | Not started |
| M7 | Rolling release | Testing/stable channels, signed metadata, reproducible builds, upgrades | Not started |

## M0 checklist

- [x] Fedora 1.x backed up locally and to a private GitHub repository
- [x] Clean `event-horizon` branch based on preserved history
- [x] Main project skeleton and build controller
- [x] Kernel builder skeleton
- [x] SPK and SPKBUILD draft specifications
- [x] Fastfetch and ASCII art migrated; fresh `os-release`
- [ ] Final verification, commits, and pushes (in progress)

## Rules

- Never claim a distribution is bootable without an actual boot test.
- Never publish fake binaries, checksums, or signatures.
- Mark unfinished work as pending in `STATUS.md` and the handoff.
