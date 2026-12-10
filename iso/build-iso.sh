#!/usr/bin/env bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
out="$project/out"
work="$out/work/iso"
root="$out/rootfs"
image="${SILEN_DEV_IMAGE:-localhost/silen-dev:trixie}"
jobs="${JOBS:-$(nproc)}"
stage="${1:-iso}"
publish_diagnostic=0
if [[ "$stage" == diagnostic ]]; then
    stage=smoke
    publish_diagnostic=1
fi
die() { printf 'iso: %s\n' "$*" >&2; exit 1; }

(($# <= 1)) || die "usage: build-iso.sh [grub | smoke | diagnostic]"
[[ "$stage" == iso || "$stage" == grub || "$stage" == smoke ]] || die "unknown stage $stage"
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || die "JOBS must be a positive integer"
if [[ "$stage" == iso ]]; then
    [[ -f "$root/usr/lib/systemd/systemd" && -f "$root/usr/lib/os-release" && -x "$root/usr/bin/bash" ]] ||
        die "run the independent bootstrap first"
    grep -Eq '^ID=(silen|"silen")$' "$root/usr/lib/os-release" && ! grep -q '^ID_LIKE=' "$root/usr/lib/os-release" ||
        die "root filesystem must identify as independent Silen"
    [[ -x "$out/work/spk" ]] || die "run ./build.sh spk first"
fi
for dir in "$work" "$work/sources" "$out/logs" "$out/iso"; do
    [[ "$(realpath -m -- "$dir")" == "$dir" ]] || die "unsafe directory $dir"
    mkdir -p -- "$dir"
done
exec 9>"$work/lock"
flock 9
[[ "$(podman info --format '{{.Host.Security.Rootless}}')" == true ]] || die "rootless Podman is required"
log="$(mktemp "$out/logs/iso-XXXXXXXX.log")"
printf 'ISO build log: %s\n' "$log"
exec > >(tee -a "$log") 2>&1

archive=grub-2.14.tar.xz
signer=BE5C23209ACDDACEB20DB0A28C8189F1988C2166
if [[ ! -x "$work/grub/bin/grub-mkstandalone" ]]; then
    download() {
        local url="$1" dest="$2"
        if [[ ! -f "$dest" ]]; then
            curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 -o "$dest.part" "$url"
            mv -T -- "$dest.part" "$dest"
        fi
    }
    source="$work/sources/$archive"
    download "https://ftp.gnu.org/gnu/grub/$archive" "$source"
    download "https://ftp.gnu.org/gnu/grub/$archive.sig" "$source.sig"
    download "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$signer" "$work/sources/$signer.asc"
    keys="$(mktemp -d "$work/keys-XXXXXXXX")"
    gpg --no-options --homedir "$keys" --batch --import "$work/sources/$signer.asc"
    gpg --no-options --homedir "$keys" --batch --export "$signer" > "$keys/trusted.gpg"
    gpgv --homedir "$keys" --keyring trusted.gpg --status-fd 1 "$source.sig" "$source" |
        awk -v expected="$signer" '$2 == "VALIDSIG" && $NF == expected {valid=1} END {exit !valid}'
    rm -rf -- "$keys"
    podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
        --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:Z" -w /work \
        "$image" bash -s -- "$archive" "$jobs" <<'BUILD'
set -euo pipefail
scratch="$(mktemp -d /work/grub-build-XXXXXXXX)"
trap 'printf "GRUB build files: %s\n" "$scratch"' ERR
tar -xf "sources/$1" -C "$scratch"
cd "$scratch/${1%.tar.xz}"
./configure --prefix=/work/grub --target=x86_64 --with-platform=efi \
    --disable-werror --disable-nls --disable-device-mapper --disable-grub-mkfont \
    --disable-efiemu --disable-grub-themes
make -j"$2"
make DESTDIR="$scratch/install" install
"$scratch/install/work/grub/bin/grub-mkstandalone" --version
mv -T -- "$scratch/install/work/grub" /work/grub
cd /work
rm -rf -- "$scratch"
BUILD
fi
[[ "$stage" != grub ]] || exit 0

shopt -s nullglob
kernels=("$out/packages"/linux-[0-9]*-1-x86_64.spk)
(("${#kernels[@]}" == 1)) || die "place exactly one kernel package in out/packages"
scratch="$(mktemp -d "$work/$stage-XXXXXXXX")"
trap 'printf "ISO build files: %s\n" "$scratch"' ERR
install -d "$scratch/root" "$scratch/cd/boot" "$scratch/cd/efi/boot"
kernel_args='root=live:LABEL=SILEN_LIVE rd.live.image rd.live.overlay.overlayfs=1'
if [[ "$stage" == iso ]]; then
    cp -a -- "$root/." "$scratch/root/"
    for dir in usr/bin usr/share/silen etc/xdg/fastfetch; do
        [[ "$(realpath -m -- "$scratch/root/$dir")" == "$scratch/root/$dir" ]] ||
            die "unexpected symlink in target path $dir"
    done
    install -Dm755 "$out/work/spk" "$scratch/root/usr/bin/spk"
    install -Dm644 "$project/config/fastfetch/config.jsonc" "$scratch/root/etc/xdg/fastfetch/config.jsonc"
    install -Dm644 "$project/config/fastfetch/fastfetch.txt" "$scratch/root/usr/share/silen/fastfetch.txt"
else
    install -d "$scratch/root/etc/spk" "$scratch/root/var/lib" \
        "$scratch/initramfs/dev" "$scratch/initramfs/sys" "$scratch/initramfs/proc" "$scratch/initramfs/tmp" \
        "$scratch/initramfs/target/etc/spk" "$scratch/initramfs/target/var/lib"
    printf 'silen-independent1\n' > "$scratch/root/etc/spk/root"
    printf 'silen-independent1\n' > "$scratch/initramfs/target/etc/spk/root"
    install -Dm755 "$out/work/spk" "$scratch/initramfs/target/usr/bin/spk"
    install -Dm644 "$project/config/os-release" "$scratch/initramfs/target/usr/lib/os-release"
    cp -- "${kernels[0]}" "$scratch/initramfs/target/"
    install -Dm755 "$out/work/spk" "$scratch/test-package/usr/bin/spk-smoke"
    cat > "$scratch/metadata.toml" <<'META'
name = "spk-smoke"
version = "1"
release = 1
architecture = "x86_64"
description = "SPK ISO smoke test"
license = "MIT"
META
    (cd -- "$scratch/initramfs/target"; "$out/work/spk" pack "$scratch/metadata.toml" "$scratch/test-package")
    if [[ "${SILEN_SMOKE_APPS:-0}" == 1 ]]; then
        target="$scratch/initramfs/target"
        install -d "$target/probe-packages"
        cp -- "$work/smoke-packages/"*.spk "$target/probe-packages/"
        ln -s usr/lib "$target/lib64"
        ln -s ../usr/lib/os-release "$target/etc/os-release"
        install -Dm644 "$project/config/fastfetch/config.jsonc" "$target/etc/xdg/fastfetch/config.jsonc"
        install -Dm644 "$project/config/fastfetch/fastfetch.txt" "$target/usr/share/silen/fastfetch.txt"
    fi
    kernel_args=
    cat > "$scratch/init.go" <<'GO'
package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"syscall"
	"unsafe"
)

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		syscall.Reboot(syscall.LINUX_REBOOT_CMD_POWER_OFF)
		os.Exit(1)
	}
}

func run(binary string, args ...string) {
	cmd := exec.Command(binary, args...)
	cmd.SysProcAttr = &syscall.SysProcAttr{Chroot: "/target"}
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	check(cmd.Run())
}

func enableLoopback() {
	socket, err := syscall.Socket(syscall.AF_INET, syscall.SOCK_DGRAM, 0)
	check(err)
	defer syscall.Close(socket)
	var request struct {
		name [16]byte
		flags uint16
		padding [22]byte
	}
	copy(request.name[:], "lo")
	request.flags = syscall.IFF_UP
	_, _, errno := syscall.Syscall(syscall.SYS_IOCTL, uintptr(socket), syscall.SIOCSIFFLAGS, uintptr(unsafe.Pointer(&request)))
	if errno != 0 {
		check(errno)
	}
}

func main() {
	_ = syscall.Mount("devtmpfs", "/dev", "devtmpfs", 0, "")
	console, err := os.OpenFile("/dev/console", os.O_RDWR, 0)
	if err != nil {
		check(err)
	}
	os.Stdout, os.Stderr = console, console
	check(syscall.Mount("sysfs", "/sys", "sysfs", 0, ""))
	check(syscall.Mount("proc", "/proc", "proc", 0, ""))
	_, err = os.Stat("/sys/firmware/efi")
	check(err)
	release, err := os.ReadFile("/proc/sys/kernel/osrelease")
	check(err)
	fmt.Printf("OVMF booted Linux %s", release)
	files, err := filepath.Glob("/target/linux-*.spk")
	check(err)
	if len(files) != 1 {
		check(fmt.Errorf("expected a kernel package, found %d", len(files)))
	}
	spk := "/usr/bin/spk"
	kernel := "/" + filepath.Base(files[0])
	run(spk, "--version")
	run(spk, "verify", kernel)
	run(spk, "get", kernel)
	run(spk, "get", "/spk-smoke-1-1-x86_64.spk")
	run("/usr/bin/spk-smoke", "--version")
	run(spk, "ls")
	run(spk, "rm", "spk-smoke")
	_, err = os.Lstat("/target/usr/bin/spk-smoke")
	if !os.IsNotExist(err) {
		check(fmt.Errorf("SPK did not remove the test package: %v", err))
	}
	if _, err := os.Stat("/target/probe-packages"); err == nil {
		for _, name := range []string{"glibc", "ncurses", "hello", "fastfetch", "tree", "vim", "nano"} {
			files, err := filepath.Glob("/target/probe-packages/" + name + "-[0-9]*.spk")
			check(err)
			if len(files) != 1 {
				check(fmt.Errorf("expected one %s package, found %d", name, len(files)))
			}
			run(spk, "get", "/probe-packages/"+filepath.Base(files[0]))
		}
		run("/usr/bin/hello")
		run("/usr/bin/fastfetch", "--config", "/etc/xdg/fastfetch/config.jsonc")
		run("/usr/bin/tree", "--version")
		run("/usr/bin/vim", "--version")
		run("/usr/bin/nano", "--version")
		run(spk, "rm", "hello")
		if _, err := os.Lstat("/target/usr/bin/hello"); !os.IsNotExist(err) {
			check(fmt.Errorf("GNU Hello was not removed: %v", err))
		}
	}
	enableLoopback()
	test := exec.Command("/spk.test", "-test.v", "-test.run=^Test(SignedSyncAndQuery|RepositoryInstall)$")
	test.Stdout, test.Stderr = os.Stdout, os.Stderr
	check(test.Run())
	fmt.Println("SILEN_KERNEL_SMOKE_OK")
	check(syscall.Reboot(syscall.LINUX_REBOOT_CMD_POWER_OFF))
}
GO
    if command -v "${GO:-go}" >/dev/null; then
        export CGO_ENABLED=0 GOOS=linux GOARCH=amd64 GOCACHE="$out/work/go-cache" GOMODCACHE="$out/work/go-mod"
        "${GO:-go}" build -trimpath -o "$scratch/initramfs/init" "$scratch/init.go"
        "${GO:-go}" -C "$project/spk" test -c -o "$scratch/initramfs/spk.test" .
    else
        podman run --rm --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
            --security-opt label=disable --userns=keep-id --user "$(id -u):$(id -g)" \
            -v "$scratch:/work:rw" -v "$project/spk:/spk:ro" -v "$out/work:/output:rw" -w /work \
            --env GOCACHE=/output/go-cache --env GOMODCACHE=/output/go-mod \
            --env CGO_ENABLED=0 --env GOOS=linux --env GOARCH=amd64 \
            "$image" bash -ec 'go build -trimpath -o initramfs/init init.go
                go -C /spk test -buildvcs=false -c -o /work/initramfs/spk.test .'
    fi
fi
"$out/work/spk" --root "$scratch/root" get "${kernels[0]}"
images=("$scratch/root/boot"/vmlinuz-*)
(("${#images[@]}" == 1)) || die "expected one installed kernel image"
install -m644 "${images[0]}" "$scratch/cd/boot/vmlinuz"
if [[ "$stage" == iso ]]; then
    release="${images[0]##*/vmlinuz-}"
    [[ -f "$work/initramfs-$release.img" ]] ||
        die "missing the matching live initramfs at out/work/iso/initramfs-$release.img"
    install -m644 "$work/initramfs-$release.img" "$scratch/cd/boot/initramfs.img"
fi
cat > "$scratch/grub.cfg" <<GRUB
serial --unit=0 --speed=115200
terminal_output console serial
set timeout=1
menuentry 'Silen Linux' {
    search --no-floppy --label SILEN_LIVE --set=root
    linux /boot/vmlinuz console=tty0 console=ttyS0,115200 $kernel_args
    initrd /boot/initramfs.img
}
GRUB

podman run --rm -i --pull=never --network none --cap-drop=ALL --security-opt no-new-privileges \
    --userns=keep-id --user "$(id -u):$(id -g)" -v "$work:/work:Z" -w "/work/${scratch##*/}" \
    "$image" bash -s -- "$jobs" "$stage" <<'BUILD'
set -euo pipefail
if [[ "$2" == smoke ]]; then
    (cd initramfs; find . -print0 | sort -z | cpio --null -o -H newc --owner=0:0) |
        gzip -n > cd/boot/initramfs.img
else
    mkdir -p cd/LiveOS
    mksquashfs root cd/LiveOS/squashfs.img -noappend -all-root -comp zstd -processors "$1"
fi
/work/grub/bin/grub-mkstandalone --directory=/work/grub/lib/grub/x86_64-efi --format=x86_64-efi \
    --fonts='' --locales='' --modules='part_gpt part_msdos iso9660 search search_label serial linux normal' \
    --output=cd/efi/boot/bootx64.efi "boot/grub/grub.cfg=grub.cfg"
truncate -s 16M cd/efi.img
mformat -i cd/efi.img ::
mmd -i cd/efi.img ::/efi ::/efi/boot
mcopy -i cd/efi.img cd/efi/boot/bootx64.efi ::/efi/boot/bootx64.efi
xorriso -as mkisofs -V SILEN_LIVE -e efi.img -no-emul-boot -o silen.iso cd
sha256sum silen.iso > silen.iso.sha256
if [[ "$2" == smoke ]]; then
    cp /usr/share/OVMF/OVMF_VARS_4M.fd vars.fd
    timeout 90 qemu-system-x86_64 -machine q35,accel=tcg -m 768 -smp 2 \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file=vars.fd -cdrom silen.iso -boot d -nic none \
        -nographic -monitor none -no-reboot | tee serial.log
    tr -d '\r' < serial.log | grep -Fx SILEN_KERNEL_SMOKE_OK
fi
BUILD

if [[ "$stage" == smoke ]]; then
    if ((publish_diagnostic)); then
        mv -T -- "$scratch/silen.iso" "$out/iso/silen-diagnostic.iso"
        (cd -- "$out/iso"; sha256sum silen-diagnostic.iso > silen-diagnostic.iso.sha256)
        printf 'Verified diagnostic ISO: %s/iso/silen-diagnostic.iso\n' "$out"
    fi
    printf 'Kernel boot test files: %s\n' "$scratch"
    exit
fi
mv -T -- "$scratch/silen.iso" "$out/iso/silen.iso"
mv -T -- "$scratch/silen.iso.sha256" "$out/iso/silen.iso.sha256"
rm -rf -- "$scratch"
printf 'ISO assembled at %s/iso/silen.iso\n' "$out"
