Name: silen-installer
Version: 0.1
Release: 1%{?dist}
Summary: Native Silen Linux live installer
License: LicenseRef-Silen
Source0: installer.tar.gz
BuildRequires: gcc-c++, cmake, qt6-qtdeclarative-devel
Requires: qt6-qtdeclarative, qt6-qtwayland, foot, NetworkManager-tui, polkit
Requires: anaconda-tui, createrepo_c, openssl, python3-kickstart, ca-certificates
%global debug_package %{nil}
%description
Qt Quick frontend and authenticated Silen Linux installation helper.
The installed system uses the Fedora 45 package base.
%prep
%setup -q -n installer
%build
%cmake -DCMAKE_CXX_COMPILER=/usr/bin/g++
%cmake_build
%install
%cmake_install
%files
%{_bindir}/silen-installer
%{_libexecdir}/silen
%{_datadir}/applications/silen-installer.desktop
%{_datadir}/polkit-1/actions/org.silen.install.policy
