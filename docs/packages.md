# Packages

The release repository for Fedora 45 Everything supplies the signed base packages. The image retains Fedora's standard release and updates repositories for live DNF use. The build resolves an empty installroot with weak dependencies disabled and pins the RPM bytes in `builder/config/fedora45.sha256`. The explicit selections in `builder/config/packages.conf` cover the desktop, firmware, English locale, networking and audio. The generated `packages.txt` lists the installed versions.

The session pairs release builds of the Rust InstantWM, InstantMenu and InstantCLI tools. The spec wraps their upstream x86_64 GNU binaries and includes their licenses, the menu helper scripts, the window manager's IPC client and the supplied manual pages. RPM derives shared-library requirements from the ELF binaries. The desktop shortcuts use the upstream TOML binding schema. Super+D uses the InstantCLI application launcher and InstantMenu, and `instantmenu_run` offers a command-name launcher.

The spec and source lock identify the inputs to rebuild these RPMs. The generated source RPM contains the inputs used by the spec. The WM and CLI source archives provide upstream source and licensing information. [InstantWM](https://github.com/instantOS/instantWM/releases/tag/v0.9.0) · [InstantMenu](https://github.com/instantOS/instantMENU/releases/tag/v5.2.4) · [InstantCLI](https://github.com/instantOS/instantCLI/releases/tag/v0.18.0)

The Wayland branch adds foot, XWayland, SDDM, Qt Quick, the wlr and GTK portals, BlueZ, JetBrains Mono, Noto Serif, CJK and Font Awesome symbol coverage. `live-packages.conf` adds the Anaconda TUI, dracut-live and installation utilities to the live system. `target.sha256` locks the persistent Fedora package selection.
