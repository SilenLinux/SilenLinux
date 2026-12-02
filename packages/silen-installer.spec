Name: silen-installer
Version: 0.1
Release: 1%{?dist}
Summary: Native Silen Linux live installer
License: LicenseRef-Silen
Source0: installer.tar.gz
Source1: installer-pic.png
BuildRequires: gcc-c++, cmake, qt6-qtdeclarative-devel
Requires: qt6-qtdeclarative, qt6-qtwayland, foot, NetworkManager-tui, polkit
Requires: anaconda-tui, createrepo_c, libxcrypt, python3-kickstart, ca-certificates
%global debug_package %{nil}
%description
Qt Quick frontend and authenticated Silen Linux installation helper.
The installed system uses the Fedora 45 package base.
%prep
%setup -q -n installer
%build
%cmake -DCMAKE_CXX_COMPILER=/usr/bin/g++ -DSILEN_INSTALLER_ARTWORK=%{SOURCE1}
%cmake_build
%install
%cmake_install
%files
%{_bindir}/silen-installer
%{_libexecdir}/silen
%{_datadir}/applications/silen-installer.desktop
%{_datadir}/polkit-1/actions/org.silen.install.policy
