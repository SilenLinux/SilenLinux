# Silen Linux live image

## Build artifact

| Item | Result |
| --- | --- |
| ISO | [Silen-Linux-45-x86_64.iso](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/Silen-Linux-45-x86_64.iso) |
| Local build directory | `builder/output/20261130T145029Z-85336/` |
| Size | 1,189,337,088 bytes (1.108 GiB) |
| SHA256 | `1f16c673138dacfe67b45c763a9356e871013d9e03037bdf885eb95b52ca4b4f` |
| Final compose duration | 232 seconds on this host, with the package cache populated |
| Build records | [Log](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/build.log), [checksums](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/SHA256SUMS), [RPM manifest](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/packages.txt), [initramfs contents](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/initrd-files.txt) |

Two independent builds from empty installroots on this Fedora host produced byte-identical ISOs. The second took 274 seconds while the QEMU tests ran. Both SHA256 files matched, and `cmp` verified every byte of the ISOs and their installed-package manifests. The builder fixes image timestamps and keeps compose-time DNF logs, transaction state and the transient ldconfig cache out of the root image. [Second build log](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/repeat-build.log) · [Second checksum](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/repeat-SHA256SUMS)

## Foundation

Silen uses Fedora Linux 45 for x86_64, with systemd, DNF5 and Fedora's signed Everything release packages. The frozen release repository and a SHA256 lock for each selected RPM make the package set repeatable. The live system includes the normal Fedora updates repository. [Fedora 45 release](https://fedoraproject.org/workstation/download/)

The working tree was clean at the start. The old build referenced an empty Git submodule with no .gitmodules mapping. Its gitlink, Void service list, XBPS package selection, static resolver and libc locale settings have been removed or replaced. The ASCII logo, text logo, hostname and motto were retained. The previous boot artwork remains available in the Git history at `live/branding/splash.png`. Cres existed only in older Git history and the migration does not reintroduce it.

## Image building

```bash
./builder/build.sh
```

DNF5 installs into a fresh directory in a private offline namespace. Fedora's dracut-live mounts the EROFS image with a writable RAM overlay. GRUB, mtools and xorriso create the removable-media EFI executable, FAT image, El Torito entry and GPT from regular files. This approach keeps Anaconda and its disk-installation path out of the compose. Fedora's Lorax/livemedia-creator and Kickstart path was also evaluated. [DNF5 installroot](https://dnf5.readthedocs.io/en/latest/misc/installroot.7.html) · [Lorax live media](https://weldr.io/lorax/livemedia-creator.html)

All required host tools were already present. This migration installed zero host packages. The host had no accessible KVM device, so testing used QEMU 11.1.3 with TCG, OVMF, three virtual CPUs, 3072 MiB of memory and a virtual DVD as the sole boot medium. The host's SELinux mode was enforcing. All privileged compose writes were confined to the disposable project work directory. [Host dependency list and test commands](docs/building.md)

## Desktop inputs

| Component | Release | Pinned upstream commit |
| --- | --- | --- |
| [InstantWM](https://github.com/instantOS/instantWM/releases/tag/v0.9.0) | 0.9.0 | `62a803d03e363f08a2fb2d3477ea3e8461f73d13` |
| [InstantMenu](https://github.com/instantOS/instantMENU/releases/tag/v5.2.4) | 5.2.4 | `14d999db7e525cffb85f37bd80f68c119ae5a081` |
| [InstantCLI](https://github.com/instantOS/instantCLI/releases/tag/v0.18.0) | 0.18.0 | `5b9931db51e2b6e40f89623524b76cf503e9cd51` |

These were the projects' published latest releases on November 30, 2026. The InstantWM tag and main-branch HEAD resolved to the same commit. Its Cargo project and released binary implement the Rust rewrite with X11 and Wayland backends. Silen uses its X11 session, with the current WM's documented TOML bindings and the upstream application menu. Three local RPMs wrap the checksum-pinned upstream GNU releases and own the binaries and licenses. Their source RPM is retained in `builder/cache/rpmbuild/SRPMS/`.

## Branding

The supplied `~/Downloads/splash.png` was inspected and copied byte-for-byte into the project. It is a 1376 × 768 RGB PNG with SHA256 `219e60583d298cad046b1cf4c74f979e71d568d499e6a6efbb9f061197483537`. The live Plymouth theme scales it uniformly to fit the display and centers it. Dracut embeds the theme, image, script plugin, FreeType label renderer and fonts in the initramfs. A separate GRUB entry supports visible boot diagnostics. The same image provides the desktop background.

## Verification on the published ISO

| Check | Observation |
| --- | --- |
| Media integrity | SHA256 verification passed. xorriso found volume `SILEN_LIVE`, a bootable UEFI El Torito entry and an appended GPT EFI partition. fsck.erofs decoded the compressed root without errors. |
| Boot chain | OVMF booted GRUB from the virtual DVD. Fedora kernel 7.2.11-300.fc45.x86_64 and dracut mounted the ISO, the read-only EROFS base and a writable overlay. systemd 262 reached the graphical target with SELinux enforcing. |
| Boot diagnostics | Selecting the second GRUB entry disabled Plymouth and exposed the kernel and initramfs startup messages on the serial console, including the launch of `/init`. The system reached LightDM on this path as well. |
| Plymouth | A framebuffer capture taken during boot matched the supplied artwork scaled to fit a 1280 × 800 screen. The test compares it against a letterboxed reference before the login prompt appears. |
| Login and desktop | LightDM automatically logged in the live user `silen`. InstantWM answered an IPC status request. Xorg initialized virtio graphics, and Mesa 26.2.3 reported OpenGL 4.6 via llvmpipe. |
| Desktop memory | Fastfetch reported 578.45 MiB used out of 2.82 GiB available after graphical login, before launching Firefox, the terminal or the file manager. This is one TCG guest measurement. |
| Launching applications | Virtual keyboard shortcuts opened xterm and Thunar. Super+D opened InstantMenu through InstantCLI, and typing `firefox` opened a Firefox window. Fastfetch ran with the Silen identity. |
| Network and audio | NetworkManager acquired an IPv4 address and default route on the virtual NIC. DNS resolved fedoraproject.org. WirePlumber selected an emulated Intel HDA sink, and pw-play played a sample to QEMU's silent audio backend. |
| Authentication | The MATE polkit agent displayed an authentication dialog. Entering the public live password authorized a pkexec request, which returned UID 0. |
| Package management | DNF5 listed the official Fedora release and updates repositories. RPM verified the contents of the three local desktop packages. The live system contained nmtui, NetworkManager's Wi-Fi plugin and wpa_supplicant. |
| Service health | Both system and user systemd managers reported `running` with zero failed units. The journal recorded that QEMU lacked TDX and that the first live boot had no saved ALSA mixer state. |
| Guest shutdown | systemd processed the poweroff request. QEMU recorded `guest-shutdown` and exited with status 0. In verbose mode the kernel reached ACPI S5. systemd reported that the loop backing the read-only live root was still busy during final teardown. |

Earlier boot tests exposed a LightDM session startup problem and a Plymouth scripting-plugin crash. The final image uses the current InstantWM startup environment and includes Fedora's FreeType Plymouth label plugin and font. Both fixes were exercised in the VM. A repeat compose also exposed a race when a source script changed during a build. The compose now copies its scripts, configuration and branding into its work directory before starting the offline transaction.

The normal boot captured the graphical session and the diagnostics boot captured the complete kernel-to-poweroff console. [Media integrity log](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/integrity.log) · [Plymouth](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/plymouth.png) · [Desktop](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/desktop.png) · [Launcher](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/launcher.png) · [Desktop test transcript](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/desktop-serial.log) · [Diagnostics transcript](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/diagnostics-serial.log) · [QEMU shutdown event](https://github.com/SilenLinux/SilenLinux/releases/download/fedora-45-live-20261130/diagnostics-shutdown.json)

## Limitations and remaining validation

The unsigned standalone GRUB loader requires standard UEFI with Secure Boot off. The physical-hardware checks still outstanding are vendor firmware boot, GPU acceleration, Wi-Fi association and sound through speakers or headphones. Live changes are temporary. There is no disk installer in this milestone.

## Source inventory

| Path | Change |
| --- | --- |
| `README.md`, `docs/{architecture,building,packages}.md` | Fedora architecture, build, package and desktop documentation |
| `.gitignore` | Generated cache, temporary compose trees and output |
| `builder/build.sh`, `builder/{compose,configure-root,fetch-fedora,package-desktop}.sh`, `builder/lock-fedora.py` | Main entry point, isolated build, offline package installation, configuration and package locking |
| `builder/config/{packages.conf,fedora45.sha256,grub.cfg}` | Fedora selections, exact package hashes and UEFI menu |
| `packages/{instantos.spec,upstream.sha256}` | Upstream RPM definitions, versions, source provenance and checksums |
| `desktop/instantwm/{config.toml,silen-instantwm,silen-instantwm.desktop}` | Key bindings, session startup and display-manager session |
| `branding/{logo/silen.txt,plymouth/}` | Revised text logo, Plymouth theme and original supplied image |
| `live/branding/splash.png` | Retired the previous live artwork |
| `system/config/etc/{issue,motd,dracut.conf.d,lightdm,plymouth,skel}` | Identity, live service configuration, Fastfetch and terminal defaults |
| `scripts/test-uefi.py` | Automated integrity, boot, session, GUI and shutdown tests |
| `builder/{void-mklive,config/iso.conf,config/services.conf}` | Removed obsolete Void builder inputs |
| `system/config/etc/{default/libc-locales,resolv.conf,timezone}` | Removed legacy defaults. The guest now uses Fedora conventions |
| `codex_summary.md` | Build record and validation results |
