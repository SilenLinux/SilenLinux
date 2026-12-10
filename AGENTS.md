# AGENTS.md

Keep Silen simple and natural.

## Writing

- Use comments rarely. Only explain non-obvious code, security rules or tricky logic.
- No comment banners, obvious comments or comments that repeat a function name.
- Docs should sound like a person, not a company. Short sentences, simple English.
- Avoid em dashes, corporate words, repeated info and huge heading/table/bullet structures.
- Keep security requirements and important technical details.
- Keep STATUS.md and OPENCODE_HANDOFF.md detailed enough for another agent to continue.

## Code

- Prefer simple code, small scripts and predictable folders.
- Avoid unnecessary abstraction. Use clear names.
- Don't add files that aren't needed.
- Pending work must fail with a clear message. Never fake success.
- Don't call a build bootable until it has actually booted.

## This repo

- Don't touch `/home/avren/silen_fedora`.
- `out/` is generated. Cleanup must never go outside it.
- The dev container is not the runtime base.
