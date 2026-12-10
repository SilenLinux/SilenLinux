# AGENTS.md

Keep Silen simple and natural.

## Writing

- Use comments rarely. Only explain non-obvious code, security rules or tricky logic.
- No comment banners, obvious comments or comments that repeat a function name.
- Docs should sound like a person, not a company. Short sentences, simple English.
- Avoid em dashes, corporate words, repeated info and huge heading/table/bullet structures.
- Keep security requirements and important technical details.
- Permanent text says Silen Linux or Silen. Keep 2.0, Event Horizon and the branch name out of permanent infrastructure. Release-specific names belong in `config/os-release`, announcements or historical notes.
- Keep local progress and handoff files detailed. Never track or publish them.

## Architecture

- Independent rolling release, x86_64 and UEFI only.
- glibc, systemd, Bash, merged `/usr`, ext4 by default.
- Latest stable Linux kernel, GRUB and dracut.
- NetworkManager, PipeWire, WirePlumber, Mesa, Wayland and COSMIC.
- SPK is written in Go. The graphical installer is Qt6 and C++.
- One official rolling package repository. No stable or testing channels.
- The installed system must not rely on Fedora or another distribution.

## Code

- Prefer simple code, small scripts and predictable folders.
- Avoid unnecessary abstraction. Use clear names.
- Don't add files that aren't needed.
- Pending work must fail with a clear message. Never fake success.
- Don't call a build bootable until it has actually booted.
- Never source or `eval` repository index data.

## This repo

- Don't touch `/home/avren/silen_fedora`.
- `out/` is generated. Cleanup must never go outside it.
- The dev container is not the runtime base.
- Only Fastfetch config and assets may be reused from the old Fedora tree.

## Git workflow

- Check Git status and fetch the target branch before committing. Review
  incoming changes before pushing. Preserve unrelated work.
- Commit completed, tested changes with a short message and push directly
  to the existing branch used for the work. Routine pushes need no separate
  confirmation, pull request or new branch.
- External contributors can submit pull requests.
- Force-push only with explicit instructions from the repository owner.
- Keep handoffs, internal reports, generated artifacts and credentials out
  of Git.
