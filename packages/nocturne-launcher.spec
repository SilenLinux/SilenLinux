%global debug_package %{nil}
Name: nocturne-launcher
Version: 0.2.0
Release: 1%{?dist}
Summary: GTK application launcher for InstantWM
License: MIT AND Unicode-3.0 AND Apache-2.0 WITH LLVM-exception
URL: https://github.com/aavren/nocturne-launcher
Source0: nocturne-launcher.tar.gz
BuildRequires: cargo
BuildRequires: rust
BuildRequires: pkgconfig(gtk+-3.0)
Requires: foot
Suggests: flatpak

%description
Search and launch installed desktop and Flatpak applications with a GTK interface.

%prep
%setup -q -n nocturne-launcher

%build
read -r -a rust_flags <<< "${RUSTFLAGS:-}"
rust_flags+=("--remap-path-prefix=$PWD=/usr/src/nocturne-launcher")
printf -v encoded_rust_flags '%%s\x1f' "${rust_flags[@]}"
CARGO_ENCODED_RUSTFLAGS="${encoded_rust_flags%$'\x1f'}" cargo build --frozen --release
find vendor -mindepth 2 -maxdepth 2 -type f \
    \( -iname 'license*' -o -iname 'copying*' -o -iname 'notice*' \) -print0 |
    while IFS= read -r -d '' notice; do
        install -Dm644 "$notice" "third-party-licenses/${notice#vendor/}"
    done

%install
install -Dm755 target/release/nocturne-launcher %{buildroot}%{_bindir}/nocturne-launcher

%files
%license LICENSE third-party-licenses
%doc README.md
%{_bindir}/nocturne-launcher
