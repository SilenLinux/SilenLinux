# Silen Linux

Silen is an independent rolling release Linux distro focused on simplicity.
It targets x86_64 PCs with UEFI.

Reliable by default. Powerful when you want it.

Install the [host build tools](docs/build.md), then run

```bash
git clone --recurse-submodules https://github.com/SilenLinux/SilenLinux.git
cd SilenLinux
make iso
```

The build saves the ISO and its SHA-256 checksum under `out/iso/`.
Later builds reuse compiled components.

With the desktop packages available, `make iso` uses Mesa and open
graphics drivers. `make nvidia-iso` adds NVIDIA 610.
`make nvidia-iso-legacy` adds NVIDIA 580 for supported older cards.
See the [build guide](docs/build.md) for the current desktop build status
and NVIDIA compatibility links.

Log in to the live console as `silen` with password `silen`. The root
account is locked. Desktop images start COSMIC after signing in on tty1.
Use Ctrl+Alt+F2 for a regular console. Wired DHCP uses NetworkManager.
Run `sudo nmtui` to
choose a Wi-Fi network or `sudo nmcli --ask device wifi connect "NETWORK_NAME"`.
Physical GPU and Wi-Fi tests are pending, along with Secure Boot signing.

Use `sudo spk ls` to list registered packages and `sudo spk get ./NAME.spk`
to install a local archive. Live changes are temporary. See the
[package guide](docs/packages.md) and [architecture](docs/architecture.md).
