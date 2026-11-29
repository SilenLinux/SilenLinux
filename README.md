# Silen Linux

Reliable by default. Powerful when you want it.

## Project Identity

- **Project:** Silen Linux
- **Motto:** "Reliable by default. Powerful when you want it."
- **Base distribution:** Void Linux
- **Architecture:** x86_64
- **Init system:** runit
- **Package manager:** XBPS
- **ISO builder:** void-mklive

Silen is intended to become an independent Linux distribution built on top of Void Linux.

## Project Structure

- `builder/`       ISO build infrastructure (build script, configs, void-mklive)
- `packages/`      Silen package definitions
- `repository/`    Silen XBPS repositories
- `system/`        Base system configuration
- `desktop/`       Desktop environment and applications
- `live/`          Live ISO configuration and branding
- `branding/`      Visual identity and assets
- `docs/`          Documentation
- `scripts/`       Development scripts
- `installer/`     Installer (intentionally untouched in this foundation)

## Building the ISO

The build must be run on **Void Linux** as **root**.

```bash
sudo ./builder/build.sh
```

The generated ISO is placed in `builder/output/`.

See `docs/building.md` for detailed build instructions, dependency
requirements, and how to change the package selection.

## Out of Scope

The following are intentionally NOT implemented in this foundation:

- Graphical installer, Qt installer, C++ installer backend
- Installation scripts, disk partitioning, user creation during installation
- Post-installation scripts, automatic installation to hard drive
- Cres package manager or any custom package manager
- Custom kernel, custom init system, custom bootloader

The `installer/` directory remains untouched.
