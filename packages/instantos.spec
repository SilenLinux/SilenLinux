# The upstream GNU release binaries include both WM backends.
%global debug_package %{nil}
%global __brp_strip /usr/bin/true
%global wmcommit 62a803d03e363f08a2fb2d3477ea3e8461f73d13
%global menucommit 14d999db7e525cffb85f37bd80f68c119ae5a081
%global clicommit 5b9931db51e2b6e40f89623524b76cf503e9cd51
%global menuver 5.2.4
%global cliver 0.18.0
Name: instantwm
Version: 0.9.0
Release: 1%{?dist}
Summary: instantOS tiling and floating window manager
License: MIT
URL: https://github.com/instantOS/instantWM
ExclusiveArch: x86_64
Source0: %{url}/releases/download/v%{version}/instantwm-x86_64-unknown-linux-gnu-v%{version}.tgz
Source1: https://github.com/instantOS/instantMENU/releases/download/v%{menuver}/instantmenu-x86_64-unknown-linux-gnu-v%{menuver}.tgz
Source2: https://github.com/instantOS/instantCLI/releases/download/v%{cliver}/ins-x86_64-unknown-linux-gnu-v%{cliver}.tgz
Source3: https://codeload.github.com/instantOS/instantWM/tar.gz/%{wmcommit}#/instantWM-%{wmcommit}.tar.gz
Source4: https://codeload.github.com/instantOS/instantCLI/tar.gz/%{clicommit}#/instantCLI-%{clicommit}.tar.gz
Source5: https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/NerdFontsSymbolsOnly.tar.xz
Requires: instantmenu = %{menuver}
Requires: instantcli = %{cliver}
%description
The released Rust window manager and its IPC client.

%package -n instantmenu
Version: %{menuver}
Summary: instantOS keyboard-driven menu
License: MIT
URL: https://github.com/instantOS/instantMENU
%description -n instantmenu
Graphical menu and command launcher for X11 and Wayland.

%package -n instantcli
Version: %{cliver}
Summary: instantOS desktop helpers
License: GPL-2.0-only
URL: https://github.com/instantOS/instantCLI
%description -n instantcli
The ins command used by instantWM for launch and desktop commands.

%package -n silen-symbols-fonts
Version: 3.5.1
Summary: Nerd Fonts monospaced terminal fallback symbols
License: LicenseRef-Nerd-Fonts-Collection
%description -n silen-symbols-fonts
The monospaced symbols font from the official Nerd Fonts release.

%prep
%setup -q -c -n payload -a 1 -a 2 -a 3 -a 4

mkdir symbols
tar -xf %{SOURCE5} -C symbols

%install
install -Dm644 symbols/SymbolsNerdFontMono-Regular.ttf %{buildroot}%{_datadir}/fonts/silen-symbols/SymbolsNerdFontMono-Regular.ttf
install -d %{buildroot}%{_bindir} %{buildroot}%{_mandir}/man1
install -pm755 instantwm-x*/{instantwm,instantwmctl} instantmenu-x*/{instantmenu,instantmenu_run,instantmenu_path,itest} ins-x*/ins %{buildroot}%{_bindir}/
install -pm644 instantWM-*/instantwm.1 instantmenu-x*/instantmenu.1 %{buildroot}%{_mandir}/man1/
install -Dm644 instantWM-*/resources/instantwm-session.target %{buildroot}%{_userunitdir}/instantwm-session.target

%files
%license instantWM-*/LICENSE
%{_bindir}/instantwm
%{_bindir}/instantwmctl
%{_mandir}/man1/instantwm.1*
%{_userunitdir}/instantwm-session.target

%files -n instantmenu
%license instantmenu-x*/LICENSE
%{_bindir}/instantmenu*
%{_bindir}/itest
%{_mandir}/man1/instantmenu.1*

%files -n instantcli
%license instantCLI-*/LICENSE
%{_bindir}/ins

%files -n silen-symbols-fonts
%license symbols/LICENSE
%{_datadir}/fonts/silen-symbols/
