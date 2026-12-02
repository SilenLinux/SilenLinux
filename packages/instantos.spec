# Package the upstream instantOS helper release binaries.
%global debug_package %{nil}
%global __brp_strip /usr/bin/true
%global menuver 5.2.4
%global cliver 0.18.0
%global clicommit 5b9931db51e2b6e40f89623524b76cf503e9cd51
Name: instantmenu
Version: %{menuver}
Release: 1%{?dist}
Summary: instantOS keyboard-driven menu
License: MIT
URL: https://github.com/instantOS/instantMENU
ExclusiveArch: x86_64
Source0: %{url}/releases/download/v%{menuver}/instantmenu-x86_64-unknown-linux-gnu-v%{menuver}.tgz
Source1: https://github.com/instantOS/instantCLI/releases/download/v%{cliver}/ins-x86_64-unknown-linux-gnu-v%{cliver}.tgz
Source2: https://codeload.github.com/instantOS/instantCLI/tar.gz/%{clicommit}#/instantCLI-%{clicommit}.tar.gz
Source3: https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/NerdFontsSymbolsOnly.tar.xz

%description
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
%setup -q -c -n payload -a 1 -a 2

mkdir symbols
tar -xf %{SOURCE3} -C symbols

%install
install -Dm644 symbols/SymbolsNerdFontMono-Regular.ttf %{buildroot}%{_datadir}/fonts/silen-symbols/SymbolsNerdFontMono-Regular.ttf
install -d %{buildroot}%{_bindir} %{buildroot}%{_mandir}/man1
install -pm755 instantmenu-x*/{instantmenu,instantmenu_run,instantmenu_path,itest} ins-x*/ins %{buildroot}%{_bindir}/
install -pm644 instantmenu-x*/instantmenu.1 %{buildroot}%{_mandir}/man1/

%files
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
