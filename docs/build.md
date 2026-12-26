# Build Silen

Install GNU Make, Bash, Git, rootless Podman, curl, GnuPG with gpgv,
Python 3, tar, XZ, Zstandard, Coreutils, systemd-hwdb and util-linux with flock.
The first build prepares the development container and compiles the independent
system. Later builds reuse valid artifacts. Set `JOBS=4` to choose the
number of compile jobs. The default uses available memory and CPU cores.

```bash
make iso
make iso umbriel
make iso niri
make iso hyprland
make nvidia-iso
make nvidia-iso hyprland
make nvidia-iso-legacy
make nvidia-iso-legacy hyprland
make kernel
make kernel VERSION=7.3.8
make kernel REBUILD=1
make bootstrap
make spk
make help
```

`make kernel` checks kernel.org for the latest stable version. `make iso`
reuses the selected version unless you set `VERSION`. Kernel and header
packages go in `out/packages/`. The builder verifies the upstream signature
and the cached packages. A new kernel package revision keeps the previous
archives available. The kernel release, module directory and headers all use
the same revision. The ISO and Dracut initramfs have their own cache checks.

The ISO targets reuse the selected kernel, package cache and compatible
base system builds. The builder checks the cached root against its inputs and its
SHA-256 before adding any profile-specific files. The standard image
is `out/silen-iso/silen-linux-x86_64.iso`. NVIDIA 610 is
`out/nvidia-iso/silen-linux-nvidia-x86_64.iso`. NVIDIA 580 is
`out/nvidia-legacy/silen-linux-nvidia-legacy-x86_64.iso`.
Each image has a SHA-256 sidecar.

Stage the desktop archives listed in `config/desktop.list` under
`out/packages/`. For COSMIC, a local `out/packages/desktop.list`
overrides that manifest. COSMIC, Umbriel, Niri and Hyprland each have
their own complete, explicit package manifest; the build reads only the
manifest for the edition being assembled and rejects entries from another
desktop. Desktop assembly uses `update-mime-database` and
`update-desktop-database` from shared-mime-info and desktop-file-utils on
the build host.

On COSMIC use the full cosmic-applets package. It provides the network agent,
panel buttons and dock application list. Panel defaults and favorites
live under `/usr/share/cosmic`. User settings take precedence.

All profiles use `config/repository.toml` for the official signed index.
The build fetches missing archives pinned in `config/live-packages` and
checks their SHA-256 digests before installing them through SPK.
For Flatpak, stage the cached Duktape, Polkit and Flatpak helper archives
marked `local` in `config/flatpak/packages.list` under `out/packages/`.
The builder checks their digests and fetches the published dependencies.

The graphics packages use the independent Silen toolchain. The NVIDIA
userspace libraries come from the vendor.

## Wayland editions

| Desktop | Build | Alias | Output |
| --- | --- | --- | --- |
| [Umbriel](https://github.com/noctalia-dev/umbriel) | `make iso umbriel` | `make iso-umbriel` | `out/silen-iso-umbriel/` |
| [Niri](https://github.com/niri-wm/niri) | `make iso niri` | `make iso-niri` | `out/silen-iso-niri/` |
| [Hyprland](https://github.com/hyprwm/Hyprland) | `make iso hyprland` | `make iso-hyprland` | `out/silen-iso-hyprland/` |
| Niri, NVIDIA 610 | `make nvidia-iso niri` | | `out/nvidia-iso-niri/` |
| Umbriel, NVIDIA 610 | `make nvidia-iso umbriel` | | `out/nvidia-iso-umbriel/` |
| Hyprland, NVIDIA 610 | `make nvidia-iso hyprland` | | `out/nvidia-iso-hyprland/` |
| Niri, NVIDIA 580 | `make nvidia-iso-legacy niri` | | `out/nvidia-legacy-niri/` |
| Umbriel, NVIDIA 580 | `make nvidia-iso-legacy umbriel` | | `out/nvidia-legacy-umbriel/` |
| Hyprland, NVIDIA 580 | `make nvidia-iso-legacy hyprland` | | `out/nvidia-legacy-hyprland/` |

For each build, stage the SPKs listed in that edition's manifest:
`config/wayland/umbriel.list`, `config/wayland/niri.list` or
`config/wayland/hyprland.list`, in `out/packages/`. Each manifest is
complete and explicit: it includes the shared Wayland base and the
edition's compositor, applications and shell packages, and contains no
COSMIC desktop or icon packages. The standard, NVIDIA 610 and NVIDIA 580
variants of an edition use the same desktop manifest. These packages are
local until signed repository publication. Recipes live in the
[packages repository](https://github.com/SilenLinux/packages/tree/main/desktop).
Use Silen build tools and libraries. Check each archive with `spk verify`.
The builder runs `spk plan` and installs the packages through SPK. The
root cache is keyed on the resolved package set, so a changed edition
manifest rebuilds it and each image carries only its own desktop packages. The installer reads the edition
from the image metadata and installs that desktop; the request has no
desktop field, and the Welcome page shows the detected edition as
information only. COSMIC images, including the NVIDIA COSMIC images, use
the same fixed-profile rule. `make nvidia-iso hyprland` and
`make nvidia-iso-legacy hyprland` use the same Wayland desktop and add the
matching NVIDIA driver. Build one image at a time.

The first live login starts the compositor on tty1. The installer opens
once per live session. Installed systems use a password login on tty1.
Desktop output goes to `$XDG_RUNTIME_DIR/desktop.log`. Use a 3D-capable
VirtIO GPU with VirGL for QEMU tests. Niri skips software EGL devices.

Niri and Umbriel use Super+Return for Kitty, Super+B for Firefox,
Super+Q to close a window and Print for a screenshot. Niri uses
Super+Space for Fuzzel and Super+Shift+Escape to exit; its Yambar bar
opens NetworkManager's text interface from Network. Umbriel uses the
stock Umbriel compositor with the native Noctalia shell. The graphical
login screen uses Qt 6 and Quickshell. Super+Space toggles the Noctalia
launcher, Super+Escape toggles
the Noctalia session menu, and the volume and brightness keys call
wpctl and brightnessctl. Noctalia provides the bar, wallpaper,
notifications and control center. Super+Shift+Escape exits the Umbriel
session. Neither edition ships COSMIC Files or the COSMIC icon theme.

Hyprland uses the upstream example configuration. Hyprland writes it to
the user config directory on first launch. Super+Q opens Kitty, Super+C
closes a window, and Super with a number switches workspaces. The volume
keys use wpctl. The brightness keys use brightnessctl where the hardware
exposes a backlight. grim, slurp and wl-clipboard provide screenshots and
the clipboard. Mako uses its upstream appearance. There is no custom bar
or wallpaper.

Niri and Hyprland use Mako for notifications; Umbriel uses Noctalia's
notification service. The GTK portal provides file selection and settings.
The wlr portal handles screenshot and screen sharing requests. The live
image opens the installer once. An installed system does not.

To check a local image, run `sha256sum -c silen-linux-niri-x86_64.iso.sha256`
from its output directory, such as `out/silen-iso-niri/`.

## NVIDIA profiles

Choose NVIDIA 610 for a GPU on the [610 supported-products list](https://download.nvidia.com/XFree86/Linux-x86_64/610.57.04/README/supportedchips.html).
Choose NVIDIA 580 for an older GPU on the [580 supported-products list](https://download.nvidia.com/XFree86/Linux-x86_64/580.196.11/README/supportedchips.html).

`make clean` removes temporary build files and obsolete images. It keeps
the current ISO, source downloads, toolchain, binary packages and logs.
`make distclean` removes all of `out/`, including the reusable artifacts.

Run `make bootstrap STAGE=cross-cxx` to build the cross C++ compiler
and its target libraries. This toolchain is cached separately in
`out/work/bootstrap/cxx-tools/`.

The development image uses the pinned base in `config/Containerfile`. Its
tools compile the independent Silen sysroot. A future independent package
build image will use Silen libraries and tools. Use `make packages` with
a verified independent `SPK_BUILD_IMAGE` digest. The official image is
still pending.

## Boot in a VM

The ISO uses UEFI. Secure Boot signing is pending. With QEMU and OVMF
available, point `OVMF_CODE` and `OVMF_VARS` to the firmware and its
matching variable template. The test copies the template and attaches
the ISO without a hard disk.

```bash
(cd out/silen-iso && sha256sum -c silen-linux-x86_64.iso.sha256)
python3 iso/test-live.py "$OVMF_CODE" "$OVMF_VARS"
```

Use `--usb` to test the same image as an emulated USB drive. Add
`--hello-package PATH` with a self-contained GNU Hello SPK archive
to check DHCP, HTTPS and the live package install and removal. Add
`--signed-repo` with OpenSSL available to test a temporary signed
repository and dependency installation. Add `--public-repo` to test the
official index, unprivileged queries and six package installs over HTTPS.
Use at least `--memory 4096` for the full desktop run. Logs are saved under
`out/logs/`.

Use `--graphics` to attach virtual DRM and HDA devices and check that
the running kernel detects them. Use `--desktop --virgl` to check
COSMIC, the portal, Files, Edit, Settings and Terminal with a QEMU GTK
display that supports OpenGL. Add `--settings-pages` for screenshots of
the settings pages. Use `--panel-probe` only with a 1280x800 guest at
scale 1 and the live panel defaults. It clicks the menus and launches
Files from the dock. Check the screenshots visually. If virgl reports
no surface, capture the private VM display separately.
The desktop test also creates two simulated radios in the guest, scans
for a temporary WPA network and connects to it. Use `--audio-probe` with
a Silen PipeWire tone generator to check recorded HDA audio.
Use `--profile nvidia` or `--profile nvidia-legacy` to select a driver
image. Virtual graphics test the fallback when the guest has no
supported NVIDIA GPU. Physical acceleration still needs hardware
testing.

## Hardware checks

Log in on tty1 to start COSMIC. Use Ctrl+Alt+F2 for diagnostics.
Start with the selected profile, the kernel and the active drivers.

```bash
cat /usr/share/silen/live-profile
uname -r
lspci -nnk
lsusb
lsmod | grep -E 'nvidia|nouveau|i915|xe|amdgpu|virtio_gpu|wifi|rtw|mt76|ath|brcm'
ls -l /dev/dri
grep -H . /sys/class/drm/card*-*/status
loginctl --no-pager seat-status seat0
systemctl --user show-environment | grep -E '^(XDG_SESSION_TYPE|DISPLAY|WAYLAND_DISPLAY)='
sudo journalctl -b -t cosmic-comp -n 60
tail -n 40 "$XDG_RUNTIME_DIR/cosmic.log"
```

On an NVIDIA image with a compatible card, also run

```bash
modinfo -F version nvidia
cat /proc/driver/nvidia/version
sudo cat /sys/module/nvidia_drm/parameters/{modeset,fbdev}
ls -l /dev/nvidia*
nvidia-smi
sudo journalctl -b -u silen-nvidia-devices
```

NetworkManager handles DHCP and DNS through systemd-resolved.
Its Wi-Fi plugin uses wpa_supplicant over D-Bus with nl80211. This
backend passed scanning and WPA-PSK association with simulated radios,
so the image keeps one supplicant. On the desktop live image only root
and the live account can manage connections on the system bus. Check
the adapter, firmware and radio before connecting.

```bash
ip -br link
rfkill list
nmcli device status
systemctl is-active NetworkManager wpa_supplicant
sudo journalctl -b -k | grep -Ei 'firmware|cfg80211|rtw|wifi|drm|nvrm'
nmcli -f SIGNAL,SECURITY device wifi list --rescan yes
nmtui
getent ahostsv4 kernel.org
locale charmap
printf '┌──┐\n│  │\n└──┘\n'
```

Use nmtui to join a network. Check the borders in both the console
and COSMIC Terminal. Keep network names, addresses, serial numbers and
passwords out of shared logs.

The live image starts the selected desktop on tty1 as `silen`. After logout, tty1
returns to the regular login prompt. If COSMIC startup fails, the login shell
stays open and prints the log location. Other terminals require login.

An installer should provision accounts and the hostname for the target
system. Use the reusable packages and keep the live image's tty1 drop-in,
`/usr/libexec/silen-live-getty`, `/etc/profile.d/silen-cosmic.sh`, live
home setup, shadow, sudoers and NetworkManager policy out of the target.
