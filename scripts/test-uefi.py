#!/usr/bin/python3
"""Boot the actual ISO in OVMF, drive the desktop, and retain evidence."""
import argparse
import fcntl
import json
import os
import select
import signal
import secrets
import shutil
import socket
import subprocess
import tempfile
import threading
import time
from pathlib import Path

import pexpect
from pexpect.fdpexpect import fdspawn
from PIL import Image, ImageChops, ImageOps, ImageStat

ROOT = Path(__file__).resolve().parents[1]
OVMF = Path("/usr/share/edk2/ovmf")
TARGET_SERIAL = "SILEN_VALID_DISK"


def connect(path, vm):
    for _ in range(200):
        if vm.poll() is not None:
            raise RuntimeError(f"QEMU exited with {vm.returncode}")
        sock = socket.socket(socket.AF_UNIX)
        try:
            sock.connect(str(path))
            return sock
        except (FileNotFoundError, ConnectionRefusedError):
            sock.close()
            time.sleep(0.1)
    raise TimeoutError(path)


class Monitor:
    def __init__(self, sock):
        self.io = sock.makefile("rwb", buffering=0)
        json.loads(self.io.readline())
        self.call("qmp_capabilities")

    def call(self, name, **arguments):
        self.io.write(json.dumps({"execute": name, "arguments": arguments}).encode() + b"\n")
        self.io.flush()
        while True:
            reply = json.loads(self.io.readline())
            if "error" in reply:
                raise RuntimeError(reply["error"])
            if "return" in reply:
                return reply["return"]

    def key(self, *keys):
        self.call("send-key", keys=[{"type": "qcode", "data": k} for k in keys], **{"hold-time": 100})
        time.sleep(0.18)

    def click(self, x, y, width, height):
        self.call("input-send-event", events=[
            {"type":"abs","data":{"axis":"x","value":round(32767*x/width)}},
            {"type":"abs","data":{"axis":"y","value":round(32767*y/height)}}])
        time.sleep(0.5)
        for down in (True, False):
            self.call("input-send-event", events=[{"type":"btn","data":{"button":"left","down":down}}])
            time.sleep(.3)
        time.sleep(1)


    def shot(self, path):
        for _ in range(30):
            try:
                self.call("screendump", filename=str(path), format="png")
                return
            except RuntimeError as error:
                if "no surface" not in str(error):
                    raise
                time.sleep(0.2)
        raise RuntimeError("QEMU framebuffer remained unavailable")


def check_shutdown(qmp, uart, logdir, serial, filename="shutdown.json"):
    # Drain the guest console during shutdown. A full serial buffer can stall QEMU.
    deadline = time.monotonic() + 210
    channels = [qmp.io, uart]
    while time.monotonic() < deadline:
        ready, _, _ = select.select(channels, [], [], 1)
        if uart in ready:
            chunk = uart.recv(65536)
            if chunk:
                serial.write(chunk.decode("utf-8", "replace"))
            else:
                channels.remove(uart)
        if qmp.io in ready:
            line = qmp.io.readline()
            if not line:
                raise RuntimeError("QEMU exited without a guest shutdown event")
            event = json.loads(line)
            if event.get("event") == "SHUTDOWN":
                (logdir / filename).write_text(json.dumps(event, indent=2))
                if event["data"].get("reason") != "guest-shutdown":
                    raise RuntimeError(event)
                return
    qmp.shot(logdir / "failure.png")
    raise TimeoutError("Guest shutdown")


def run(iso, logdir, tmp, diagnostics, install=False, source_backend=False):
    with (logdir / "integrity.log").open("w") as log:
        def check(args, cwd=None):
            subprocess.run(args, cwd=cwd, stdout=log, stderr=subprocess.STDOUT, check=True)
        check(["sha256sum", "-c", "SHA256SUMS"], cwd=iso.parent)
        rootfs = tmp / "rootfs.erofs"
        check(["xorriso", "-osirrox", "on", "-indev", iso, "-pvd_info", "-report_el_torito", "plain",
               "-report_system_area", "plain", "-extract", "/LiveOS/rootfs.erofs", rootfs])
        check(["fsck.erofs", "--extract", "-p", rootfs])
        rootfs.unlink()
    firmware = logdir / "ovmf-vars.fd"
    shutil.copyfile(OVMF / "OVMF_VARS.fd", firmware)
    accel = "kvm" if os.access("/dev/kvm", os.R_OK | os.W_OK) else "tcg"
    args = ["qemu-system-x86_64", "-machine", "q35", "-accel", accel, "-cpu", "host" if accel == "kvm" else "max",
            "-m", "4096", "-smp", "2", "-boot", "order=d", "-no-reboot",
            "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}/OVMF_CODE.fd",
            "-drive", f"if=pflash,format=raw,file={firmware}",
            "-drive", f"media=cdrom,format=raw,readonly=on,file={iso}",
            "-chardev", f"file,id=frames,path={logdir}/frames.bin", "-device","virtio-serial-pci",
            "-device","virtserialport,chardev=frames,name=org.silen.frames", "-nic", "user,model=virtio-net-pci", "-vga", "none", "-device", "virtio-vga-gl", "-display", "egl-headless", "-device", "qemu-xhci", "-device", "usb-tablet",
            "-device", "ich9-intel-hda", "-device", "hda-duplex,audiodev=sound", "-audiodev", "none,id=sound",
            "-smbios", "type=11,value=io.systemd.credential:getty.ttys.serial=ttyS0",
            "-qmp", f"unix:{tmp}/qmp,server=on,wait=off", "-serial", f"unix:{tmp}/serial,server=on,wait=off"]
    if source_backend:
        if not install: raise ValueError("--test-backend-source requires --install")
        for script in ("install", "target", "account"):
            args.extend(["-fw_cfg",f"name=opt/silen-test/{script},file={ROOT}/installer/backend/{script}.py"])
        for config in ("target.sha256","packages.conf"):
            args.extend(["-fw_cfg",f"name=opt/silen-test/{config},file={ROOT}/builder/config/{config}"])
        for path in ("usr/libexec/silen/silen-boot-sync", "usr/libexec/silen/silen-finalize", "usr/libexec/silen/silen-branding",
                     "usr/lib/systemd/system/silen-boot-sync.path"):
            args.extend(["-fw_cfg", f"name=opt/silen-test/{Path(path).name},file={ROOT}/system/target/{path}"])
    if install:
        disk = logdir / "destination.qcow2"
        subprocess.run(["qemu-img", "create", "-f", "qcow2", disk, "22G"], check=True)
        args.extend(["-drive", f"if=none,id=target,file={disk},format=qcow2",
                     "-device", f"virtio-blk-pci,drive=target,serial={TARGET_SERIAL}"])
    (logdir / "qemu.json").write_text(json.dumps(args, indent=2))
    print(f"Booting with {accel}. Evidence in {logdir}", flush=True)
    fixture_password = secrets.token_hex(12)
    with (logdir / "qemu.log").open("w") as errors, (logdir / "serial.log").open("w", buffering=1) as serial:
        vm = subprocess.Popen(args, stderr=errors)
        try:
            with connect(tmp / "qmp", vm) as qs, connect(tmp / "serial", vm) as uart:
                qmp = Monitor(qs)
                tty = fdspawn(uart, encoding="utf-8", codec_errors="replace", timeout=100)
                tty.logfile_read = serial
                if diagnostics or install:
                    tty.expect_exact("which entry is highlighted")
                    qmp.key("down")
                    qmp.key("ret")
                    tty.expect(r"Linux version [0-9]")
                    tty.expect(r"Run /init as init process")
                try:
                    seen_splash = check_guest(tty, qmp, logdir, diagnostics, install, fixture_password, source_backend)
                except pexpect.EOF as error:
                    if install:
                        raise RuntimeError("The live guest exited before installation returned control") from error
                    raise
                check_shutdown(qmp, uart, logdir, serial)
                vm.wait(timeout=150)
                if vm.returncode:
                    raise RuntimeError(f"QEMU shutdown exit {vm.returncode}")
                if not (diagnostics or install) and not seen_splash:
                    raise RuntimeError("No boot-time frame matched the custom Plymouth image")
        finally:
            if vm.poll() is None:
                try:
                    with connect(tmp / "qmp", vm) as sock:
                        sock.settimeout(2)
                        Monitor(sock).shot(logdir / "failure.png")
                except (OSError, RuntimeError, ValueError):
                    pass
                vm.terminate()
                try:
                    vm.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    vm.kill()
                    vm.wait(timeout=10)

    if install:
        check_installed(args, iso, logdir, tmp, fixture_password)


def check_installed(live_args, iso, out, tmp, password):
    """Boot the same OVMF variable store and installed disk with the ISO detached."""
    args = list(live_args)
    cd = args.index(f"media=cdrom,format=raw,readonly=on,file={iso}")
    del args[cd-1:cd+1]
    args[args.index("order=d")] = "order=c"
    args[args.index("virtio-vga-gl")] = "virtio-vga"
    (out/"installed-qemu.json").write_text(json.dumps(args, indent=2))
    with (out/"installed-serial.log").open("w", buffering=1) as serial, (out/"installed-qemu.log").open("w") as err:
        vm = subprocess.Popen(args, stderr=err)
        try:
            with connect(tmp/"qmp",vm) as qs, connect(tmp/"serial",vm) as uart:
                monitor=Monitor(qs)
                tty=fdspawn(uart,encoding="utf-8",codec_errors="replace",timeout=300)
                tty.logfile_read=serial
                tty.expect("observatory login:")
                tty.sendline("observer")
                tty.expect("Password:")
                tty.sendline(password)
                tty.expect(r"[$]\s")
                tty.sendline("stty -echo; unset PROMPT_COMMAND; PS1='DISK> '")
                tty.expect_exact("DISK> ")
                tty.sendline("")
                tty.expect_exact("DISK> ")

                def verify(command):
                    tty.sendline(command+" && echo DISK_CHECK_PASSED")
                    tty.expect_exact("DISK> ")
                    if "DISK_CHECK_PASSED" not in tty.before:
                        raise AssertionError(f"Installed check failed: {command}\n{tty.before}")
                verify("test -d /sys/firmware/efi && systemctl is-active sddm NetworkManager && ! getent passwd silen && ! command -v silen-installer")
                verify("test -f /var/lib/silen-install-verified && ! pgrep -x instantwm && ! grep -q rd.live.image /proc/cmdline")
                verify("grep -q '^ID=silen$' /etc/os-release && grep -q '^ID_LIKE=fedora$' /etc/os-release && grep -q '^ID=silen$' /usr/lib/os-release && ! grep -q 'Fedora' /etc/os-release /usr/lib/os-release")
                verify("matchpathcon -V /")
                verify("systemctl is-active systemd-resolved && systemctl is-enabled silen-boot-sync.service"
                       " && test -s /etc/resolv.conf && test -s /run/systemd/resolve/resolv.conf"
                       " && nmcli -g IP4.ADDRESS,IP4.GATEWAY,IP4.DNS device show"
                       " && ip route show default && resolvectl status && getent ahostsv4 fedoraproject.org"
                       " && curl --fail --silent --show-error --location --max-time 60 -o /dev/null https://fedoraproject.org/")
                verify("test \"$(getenforce)\" = Enforcing && rpm -q nocturne-launcher")
                tty.sendline("sudo -S -v")
                tty.expect_exact("[sudo] password for observer: ")
                time.sleep(0.2)
                tty.sendline(password)
                tty.expect_exact("DISK> ")
                verify("grep -q 'Silen Linux' /etc/issue /etc/issue.net && sudo -n test -s /boot/efi/EFI/silen/shimx64.efi && sudo -n test -s /boot/efi/EFI/silen/grubx64.efi")
                verify("esp_uuid=$(lsblk -no PARTUUID /dev/vda1)"
                       " && sudo -n efibootmgr -v | grep -E '^Boot[[:xdigit:]]{4}\\* +Silen Linux[[:space:]]+'"
                       " | grep -Fi \"HD(1,GPT,$esp_uuid,\" | grep -Fi '\\EFI\\fedora\\shimx64.efi'")
                verify("sudo -n efibootmgr -c -d /dev/vda -p 2 -L Fedora -l '\\EFI\\fedora\\shimx64.efi'"
                       " && before=$(sudo -n efibootmgr | grep '^BootOrder:')"
                       " && sudo -n efibootmgr -C -d /dev/vda -p 1 -L Fedora -l '\\EFI\\fedora\\shimx64.efi'"
                       " && sudo -n systemctl start silen-boot-sync.service"
                       " && sudo -n systemctl start silen-boot-sync.service"
                       " && entries=$(sudo -n efibootmgr -v) && printf '%s\\n' \"$entries\""
                       " && test \"$(grep '^BootOrder:' <<< \"$entries\")\" = \"$before\""
                       " && grep -E '^Boot[[:xdigit:]]{4}\\* +Fedora[[:space:]]+HD\\(2,GPT,' <<< \"$entries\""
                       " && ! grep -E '^Boot[[:xdigit:]]{4}\\* +(Fedora|anaconda)[[:space:]]+HD\\(1,GPT,' <<< \"$entries\""
                       " && test \"$(grep -cE '^Boot[[:xdigit:]]{4}\\* +Silen Linux[[:space:]]+HD\\(1,GPT,' <<< \"$entries\")\" = 1")
                verify("csv=/boot/efi/EFI/fedora/BOOTX64.CSV"
                       " && sudo -n install -m 0644 /usr/lib/efi/shim/*/EFI/fedora/BOOTX64.CSV \"$csv\""
                       " && for i in {1..15}; do sudo -n iconv -f UTF-16LE -t UTF-8 \"$csv\" | grep -Fq ',Silen Linux,' && break; sleep 1; done"
                       " && sudo -n iconv -f UTF-16LE -t UTF-8 \"$csv\" | grep -F ',Silen Linux,'")

                verify("grep -q '^LANG=en_US.UTF-8$' /etc/locale.conf && grep -q '^LANGUAGE=en$' /etc/locale.conf && test \"$(stat -c '%a %U:%G' /etc/locale.conf)\" = '644 root:root'")
                time.sleep(2)
                verify("sudo -n chvt 2")
                time.sleep(3)
                monitor.shot(out/"installed-sddm.png")
                with Image.open(out/"installed-sddm.png").convert("L") as screen:
                    if screen.getextrema() == (0, 0):
                        raise RuntimeError("Installed SDDM framebuffer is black")
                with Image.open(out/"installed-sddm.png") as screen:
                    width, height = screen.size
                monitor.click(width // 2, height // 2 - 62, width, height)
                monitor.key("ctrl", "a")
                for key in "observer":
                    monitor.key(key)
                monitor.key("tab")
                for key in password:
                    monitor.key(key)
                monitor.key("ret")
                verify("for i in {1..45}; do pgrep -x instantwm >/dev/null && break; sleep 1; done; pgrep -x instantwm")
                verify("for i in {1..90}; do instantwmctl status && break; sleep 1; done; instantwmctl status")
                verify("export WAYLAND_DISPLAY=$(systemctl --user show-environment | sed -n 's/^WAYLAND_DISPLAY=//p'); test -S \"$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY\" && wpctl status && fastfetch && dnf5 repo list --enabled")
                monitor.key("meta_l", "spc")
                verify("for i in {1..12}; do pgrep -u \"$USER\" -f '(^|/)nocturne-launcher$' && break; sleep 1; done;"
                       " pgrep -u \"$USER\" -f '(^|/)nocturne-launcher$'")
                verify("instantwmctl -j window list | python3 -c 'import json,sys; windows=json.load(sys.stdin); "
                       "assert any(w[\"title\"] == \"nocturne launcher\" and w[\"protocol\"] == \"wayland\" for w in windows)'")
                for key in ("t", "h", "u", "n", "a", "r"):
                    monitor.key(key)
                time.sleep(2)
                monitor.key("ret")
                verify("for i in {1..15}; do pgrep -u \"$USER\" -x thunar && break; sleep 1; done;"
                       " pgrep -u \"$USER\" -x thunar")
                monitor.shot(out/"installed-desktop.png")
                tty.sendline("sudo -n systemctl --no-block poweroff")
                check_shutdown(monitor,uart,out,serial,"installed-shutdown.json")
                if vm.wait(timeout=120): raise RuntimeError("Installed guest shutdown failed")
        finally:
            if vm.poll() is None:
                vm.terminate()
                try:
                    vm.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    vm.kill()
                    vm.wait(timeout=10)


def check_guest(tty, qmp, out, diagnostics, install, fixture_password, source_backend):
    reference = Image.open(ROOT / "branding/plymouth/splash.png").convert("RGB")
    start = time.monotonic()
    seen_splash = False
    while time.monotonic() - start < 360:
        if tty.expect([r"silen login:", pexpect.TIMEOUT], timeout=2) == 0:
            break
        if diagnostics or install or seen_splash:
            continue
        try:
            qmp.shot(out / "last-boot.png")
        except RuntimeError as error:
            if "framebuffer remained unavailable" in str(error):
                continue
            raise
        if not seen_splash:
            with Image.open(out / "last-boot.png") as screen:
                sample = screen.convert("RGB").resize((128, 80))
                expected = ImageOps.pad(reference, screen.size, color=(3, 5, 10)).resize(sample.size)
                error = sum(ImageStat.Stat(ImageChops.difference(sample, expected)).mean) / 3
            if error < 2.5:
                shutil.copyfile(out / "last-boot.png", out / "plymouth.png")
                seen_splash = True
    else:
        raise TimeoutError("Serial login")
    tty.sendline("silen")
    tty.expect("Password:")
    tty.sendline("silen")
    tty.expect(r"[$]\s")
    tty.sendline("stty -echo; unset PROMPT_COMMAND; PS1='SILEN-VM> '")
    tty.expect_exact("SILEN-VM> ")
    tty.sendline("")
    tty.expect_exact("SILEN-VM> ")

    def guest(command, timeout=90, required=True):
        tty.logfile_read.write(f"\n$ {command}\n")
        tty.sendline(command + "; printf '\\nEXIT=%d\\n' $?")
        tty.expect(r"EXIT=(\d+)\r?\n", timeout=timeout)
        output, status = tty.before, int(tty.match.group(1))
        tty.expect_exact("SILEN-VM> ")
        if required and status:
            try:
                guest("echo silen | sudo -S -v", required=False)
                guest("sudo journalctl -b -u sddm --no-pager | tail -60; sudo journalctl -b -p warning --no-pager | tail -60; "
                      "tail -100 ~/.local/share/sddm/wayland-session.log; ls -l /dev/dri; "
                      "instantwmctl -j window list; lsblk; "
                      "sudo sh -c 'ls -l /tmp; tail -400 /tmp/anaconda.log; tail -200 /tmp/storage.log; "
                      "tail -200 /tmp/packaging.log; tail -100 /tmp/syslog' 2>&1", required=False)
                qmp.shot(out / "failure.png")
            except Exception as error:
                print(f"Failure diagnostics unavailable: {error}", flush=True)
            raise RuntimeError(f"Guest command exited {status}: {command}\n{output}")
        return output

    guest("export SYSTEMD_PAGER=cat PAGER=cat; echo silen | sudo -S -v")
    guest("test -d /sys/firmware/efi && test \"$(uname -n)\" = silen && id")
    guest("uname -r; findmnt /; findmnt /run/initramfs/live; findmnt /run/rootfsbase; cat /proc/cmdline")
    if diagnostics:
        guest("grep -Fw rd.plymouth=0 /proc/cmdline && grep -Fw plymouth.enable=0 /proc/cmdline")
        guest("systemctl is-system-running --wait && systemctl is-active sddm")
        tty.sendline("echo silen | sudo -S systemctl --no-block poweroff")
        return False
    guest("for i in {1..100}; do pgrep -x silen-installer && break; sleep 1; done; pgrep -ax silen-installer", 160)
    guest("for i in {1..40}; do instantwmctl -j window list | grep -i 'silen.installer' && break; sleep 1; done; instantwmctl -j window list | grep -i 'silen.installer'")
    guest("export WAYLAND_DISPLAY=$(systemctl --user show-environment | sed -n 's/^WAYLAND_DISPLAY=//p'); wayland-info > /tmp/wayland-info && grep wl_compositor /tmp/wayland-info")
    guest("df -h /run /tmp; sudo journalctl -b -u ldconfig.service --no-pager; pgrep -ax instantwm; pgrep -ax Xwayland; systemctl --failed; getenforce; wpctl status; fastfetch")
    def screenshot(name):
        # Virgl scanout lives in a GPU texture after modesetting. Capture through
        # Wayland screencopy and stream PNG bytes over a dedicated virtual port.
        stream=out/"frames.bin"
        offset=stream.stat().st_size
        if "HAS_GRIM" not in guest("command -v grim >/dev/null && echo HAS_GRIM || true"):
            return
        guest("grim /tmp/silen-frame.png && sudo tee /dev/virtio-ports/org.silen.frames < /tmp/silen-frame.png >/dev/null")
        with stream.open("rb") as frames:
            frames.seek(offset)
            (out/name).write_bytes(frames.read())
        with Image.open(out/name) as frame: frame.verify()
    screenshot("installer-welcome.png")
    if not install:
        welcome = out/"installer-welcome.png"
        if welcome.exists():
            screenshot("network-online.png")
            guest("iface=$(ip route show default | awk '{print $5; exit}'); sudo nmcli device disconnect \"$iface\"")
            time.sleep(35)
            screenshot("network-offline.png")
            guest("sudo nmcli device connect \"$iface\"; getent ahostsv4 dl.fedoraproject.org")
            time.sleep(32)
            qmp.key("alt", "right")
            screenshot("localization.png")
            qmp.key("alt", "right")
            screenshot("account.png")
        qmp.key("meta_l","ret")
        guest("for i in {1..25}; do pgrep -x foot && break; sleep 1; done; pgrep -ax foot")
        qmp.key("meta_l","d")
        guest("for i in {1..20}; do pgrep -f '(^|/)nocturne-launcher$' && break; sleep 1; done; pgrep -af '(^|/)nocturne-launcher$'")
        screenshot("launcher.png")
        for key in "firefox": qmp.key(key)
        qmp.key("ret")
        guest("for i in {1..100}; do instantwmctl -j window list | grep -i firefox && break; sleep 1; done; instantwmctl -j window list | grep -i firefox", 150)
        qmp.key("meta_l","e")
        guest("for i in {1..30}; do instantwmctl -j window list | grep -i thunar && break; sleep 1; done; instantwmctl -j window list | grep -i thunar")
        screenshot("desktop.png")
        guest("systemctl is-active sddm NetworkManager; wpctl get-volume @DEFAULT_AUDIO_SINK@; systemctl --user is-active pipewire wireplumber")
    if install:
        if source_backend:
            guest("sudo modprobe qemu_fw_cfg; for name in account target install; do sudo install -m755 /sys/firmware/qemu_fw_cfg/by_name/opt/silen-test/$name/raw /usr/libexec/silen/$name.py || break; done; for name in target.sha256 packages.conf; do sudo install -m644 /sys/firmware/qemu_fw_cfg/by_name/opt/silen-test/$name/raw /usr/share/silen/install/$name || break; done; sudo restorecon -R /usr/libexec/silen /usr/share/silen/install")
            guest("base=/usr/share/silen/install/root; fw=/sys/firmware/qemu_fw_cfg/by_name/opt/silen-test; "
                  "sudo install -Dm755 \"$fw/silen-boot-sync/raw\" \"$base/usr/libexec/silen/silen-boot-sync\" && "
                  "sudo install -Dm755 \"$fw/silen-finalize/raw\" \"$base/usr/libexec/silen/silen-finalize\" && "
                  "sudo install -Dm755 \"$fw/silen-branding/raw\" \"$base/usr/libexec/silen/silen-branding\" && "
                  "sudo install -Dm644 \"$base/etc/os-release\" \"$base/usr/share/silen/os-release\" && "
                  "sudo install -Dm644 \"$fw/silen-boot-sync.path/raw\" \"$base/usr/lib/systemd/system/silen-boot-sync.path\"")
        # Invoke the authenticated helper from the guest's serial terminal.
        # A disposable credential is generated in memory and kept out of the transcript.
        request = dict(full="Silen Tester",user="observer",host="observatory",language="en",
                       lang="en_US.UTF-8",layout="us",zone="UTC",serial=TARGET_SERIAL)
        import shlex
        # read -s avoids echoing the fixture credential. Only the guest pipe
        # carries it into the helper; shell history and command arguments omit it.
        tty.sendline("read -rs FIXTURE_PASS")
        tty.sendline(fixture_password)
        tty.expect_exact("SILEN-VM> ")
        command = "python3 -c " + shlex.quote(
            "import json,subprocess,sys; d=" + repr(request) +
            "; rows=json.loads(subprocess.check_output(['python3', '-I', '/usr/libexec/silen/target.py']))"
            "; disk,=[r for r in rows if r['serial']==d['serial'] and r['available']]"
            "; d['disk'],d['diskseq']=disk['name'],disk['diskseq']"
            "; d['password']=sys.stdin.readline().strip(); print(json.dumps(d))")
        guest("mkfifo -m600 ~/request; printf '%s\\n' '#!/bin/sh' 'pkexec /usr/libexec/silen/install.py < \"$HOME/request\" > \"$HOME/result.log\" 2>&1' 'echo $? > \"$HOME/status\"' > ~/authorize; chmod 700 ~/authorize")
        guest("printf '%s\\n' \"$FIXTURE_PASS\" | "+command+" > ~/request & instantwmctl spawn \"$HOME/authorize\"")
        guest("for i in {1..40}; do instantwmctl -j window list | grep -Ei 'Authenticate|polkit' && break; sleep 1; done; instantwmctl -j window list | grep -Ei 'Authenticate|polkit'")
        screenshot("authorization.png")
        for key in "silen": qmp.key(key)
        qmp.key("ret")
        guest("until test -s ~/status; do tail -1 ~/result.log; sleep 8; done; tail -500 ~/result.log; echo silen | sudo -S sh -c 'tail -400 /tmp/anaconda.log; tail -200 /tmp/storage.log; tail -200 /tmp/packaging.log; tail -200 /tmp/program.log; tail -100 /tmp/syslog' 2>&1; test \"$(cat ~/status)\" = 0", timeout=4000)

    tty.sendline("echo silen | sudo -S systemctl --no-block poweroff")
    print(f"Desktop checks passed. Splash frame matched: {seen_splash}", flush=True)
    return seen_splash


def handle_termination(signum, frame):
    raise SystemExit(128 + signum)


def memory_scope():
    group = Path("/proc/self/cgroup").read_text().split("0::", 1)[1].strip()
    path = Path("/sys/fs/cgroup") / group.lstrip("/")
    limit = path / "memory.max"
    if not limit.is_file() or limit.read_text().strip() != str(7 * 1024**3):
        raise SystemExit("Run under systemd-run --user --scope -p MemoryMax=7G -p MemorySwapMax=0")
    if (path / "memory.swap.max").read_text().strip() != "0":
        raise SystemExit("Set MemorySwapMax=0 on the VM scope")
    return path


def record_memory(scope, evidence, stopped):
    with (evidence / "memory.log").open("w", buffering=1) as log:
        while not stopped.is_set():
            print(time.strftime("%FT%T%z"), "bytes current",
                  (scope / "memory.current").read_text().strip(), "bytes peak",
                  (scope / "memory.peak").read_text().strip(), file=log)
            stopped.wait(5)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("iso", type=Path)
    parser.add_argument("--diagnostics", action="store_true", help="boot the GRUB diagnostics entry and verify serial boot output")
    parser.add_argument("--install", action="store_true", help="test installation on a new dedicated qcow2 disk")
    parser.add_argument("--test-backend-source", action="store_true", help="exercise current helper sources in the disposable guest overlay")
    args = parser.parse_args()
    iso = args.iso.resolve(strict=True)
    if not iso.is_file() or iso.suffix != ".iso":
        parser.error("expected a regular ISO file")
    signal.signal(signal.SIGTERM, handle_termination)
    scope = memory_scope()
    output = ROOT / "builder/output"
    with (output / ".uefi.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for comm in Path("/proc").glob("[0-9]*/comm"):
            try:
                if comm.read_text().startswith("qemu-system-"):
                    raise SystemExit("A QEMU VM is already running")
            except (FileNotFoundError, PermissionError, ProcessLookupError):
                continue
        evidence = Path(tempfile.mkdtemp(prefix="uefi-", dir=output))
        stopped = threading.Event()
        sampler = threading.Thread(target=record_memory, args=(scope, evidence, stopped))
        sampler.start()
        try:
            with tempfile.TemporaryDirectory(prefix="silen-qemu-") as private:
                run(iso, evidence, Path(private), args.diagnostics, args.install, args.test_backend_source)
        finally:
            stopped.set()
            sampler.join()
    checks = "Serial boot diagnostics" if args.diagnostics else "Desktop checks"
    (evidence / "result.txt").write_text(f"{checks} completed. Guest powered off and QEMU exited 0.\n")
    print("Guest powered off cleanly.", flush=True)
