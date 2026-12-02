%global debug_package %{nil}
%global snapshot 90891d134e72337cb2f976eb678f54c5e563252f
%global shortcommit %(printf '%.8s' %{snapshot})
Name: instantwm
Version: 0.9.0
Release: 2.git%{shortcommit}%{?dist}
Summary: Silen build of the instantOS tiling and floating window manager
License: MIT AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND ISC AND MPL-2.0 AND Unicode-3.0 AND Zlib
URL: https://github.com/instantOS/instantWM
ExclusiveArch: x86_64
Source0: instantwm-source.tar.gz
Patch0: instantwm-monitor-config-ownership.patch
BuildRequires: cargo
BuildRequires: rust
BuildRequires: patch
BuildRequires: pkgconfig(egl)
BuildRequires: pkgconfig(fontconfig)
BuildRequires: pkgconfig(freetype2)
BuildRequires: pkgconfig(gbm)
BuildRequires: pkgconfig(libdrm)
BuildRequires: pkgconfig(libinput)
BuildRequires: pkgconfig(libseat)
BuildRequires: pkgconfig(libudev)
BuildRequires: pkgconfig(wayland-server)
BuildRequires: pkgconfig(x11)
BuildRequires: pkgconfig(xft)
BuildRequires: pkgconfig(xinerama)
BuildRequires: pkgconfig(xkbcommon)
BuildRequires: pkgconfig(xrender)
Requires: instantmenu = 5.2.4
Requires: instantcli = 0.18.0

%description
Silen's InstantWM snapshot includes native DRM Wayland, a nested compositor,
XWayland, X11, and the matching instantwmctl IPC client.

%prep
%autosetup -n instantwm-source -p1

%build
read -r -a rust_flags <<< "${RUSTFLAGS:-}"
rust_flags+=(-Cdebuginfo=0 "--remap-path-prefix=$PWD=/usr/src/instantwm")
printf -v encoded_rust_flags '%%s\x1f' "${rust_flags[@]}"
CARGO_PROFILE_RELEASE_LTO=thin INSTANTWM_BUILD_COMMIT=%{snapshot} \
    CARGO_ENCODED_RUSTFLAGS="${encoded_rust_flags%$'\x1f'}" \
    cargo build --frozen --release --bin instantwm --bin instantwmctl
find vendor -mindepth 2 -maxdepth 2 -type f \
    \( -iname 'license*' -o -iname 'copying*' -o -iname 'notice*' \) -print0 |
    while IFS= read -r -d '' notice; do
        install -Dm644 "$notice" "third-party-licenses/${notice#vendor/}"
    done

%install
target_dir="${CARGO_TARGET_DIR:-target}"
install -Dm755 "$target_dir"/release/instantwm %{buildroot}%{_bindir}/instantwm
install -Dm755 "$target_dir"/release/instantwmctl %{buildroot}%{_bindir}/instantwmctl
install -Dm644 instantwm.1 %{buildroot}%{_mandir}/man1/instantwm.1
install -Dm644 resources/instantwm-session.target %{buildroot}%{_userunitdir}/instantwm-session.target

%files
%license LICENSE third-party-licenses
%{_bindir}/instantwm
%{_bindir}/instantwmctl
%{_mandir}/man1/instantwm.1*
%{_userunitdir}/instantwm-session.target
