#!/usr/bin/python3
"""Boot the actual ISO in OVMF, drive the desktop, and retain evidence."""
import argparse
import json
import os
import select
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path

import pexpect
from pexpect.fdpexpect import fdspawn
from PIL import Image, ImageChops, ImageOps, ImageStat

ROOT = Path(__file__).resolve().parents[1]
OVMF = Path("/usr/share/edk2/ovmf")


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

    def shot(self, path):
        self.call("screendump", filename=str(path), format="png")


def check_shutdown(qmp, uart, logdir, serial):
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
                (logdir / "shutdown.json").write_text(json.dumps(event, indent=2))
                if event["data"].get("reason") != "guest-shutdown":
                    raise RuntimeError(event)
                return
    qmp.shot(logdir / "failure.png")
    raise TimeoutError("Guest shutdown")


def run(iso, logdir, tmp, diagnostics):
    with (logdir / "integrity.log").open("w") as log:
        def check(args, cwd=None):
            subprocess.run(args, cwd=cwd, stdout=log, stderr=subprocess.STDOUT, check=True)
        check(["sha256sum", "-c", "SHA256SUMS"], cwd=iso.parent)
        rootfs = tmp / "rootfs.erofs"
        check(["xorriso", "-osirrox", "on", "-indev", iso, "-pvd_info", "-report_el_torito", "plain",
               "-report_system_area", "plain", "-extract", "/LiveOS/rootfs.erofs", rootfs])
        check(["fsck.erofs", "--extract", "-p", rootfs])
        rootfs.unlink()
    firmware = tmp / "vars.fd"
    shutil.copyfile(OVMF / "OVMF_VARS.fd", firmware)
    accel = "kvm" if os.access("/dev/kvm", os.R_OK | os.W_OK) else "tcg"
    args = ["qemu-system-x86_64", "-machine", "q35", "-accel", accel, "-cpu", "host" if accel == "kvm" else "max",
            "-m", "3072", "-smp", "3", "-boot", "order=d", "-no-reboot",
            "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}/OVMF_CODE.fd",
            "-drive", f"if=pflash,format=raw,file={firmware}",
            "-drive", f"media=cdrom,format=raw,readonly=on,file={iso}",
            "-nic", "user,model=virtio-net-pci", "-vga", "virtio", "-display", "none",
            "-device", "ich9-intel-hda", "-device", "hda-duplex,audiodev=sound", "-audiodev", "none,id=sound",
            "-smbios", "type=11,value=io.systemd.credential:getty.ttys.serial=ttyS0",
            "-qmp", f"unix:{tmp}/qmp,server=on,wait=off", "-serial", f"unix:{tmp}/serial,server=on,wait=off"]
    (logdir / "qemu.json").write_text(json.dumps(args, indent=2))
    print(f"Booting with {accel}. Evidence in {logdir}", flush=True)
    with (logdir / "qemu.log").open("w") as errors, (logdir / "serial.log").open("w", buffering=1) as serial:
        vm = subprocess.Popen(args, stderr=errors)
        try:
            with connect(tmp / "qmp", vm) as qs, connect(tmp / "serial", vm) as uart:
                qmp = Monitor(qs)
                tty = fdspawn(uart, encoding="utf-8", codec_errors="replace", timeout=100)
                tty.logfile_read = serial
                if diagnostics:
                    tty.expect_exact("which entry is highlighted")
                    qmp.key("down")
                    qmp.key("ret")
                    tty.expect(r"Linux version [0-9]")
                    tty.expect(r"Run /init as init process")
                seen_splash = check_guest(tty, qmp, logdir, diagnostics)
                check_shutdown(qmp, uart, logdir, serial)
                vm.wait(timeout=150)
                if vm.returncode:
                    raise RuntimeError(f"QEMU shutdown exit {vm.returncode}")
                if not diagnostics and not seen_splash:
                    raise RuntimeError("No boot-time frame matched the custom Plymouth image")
        finally:
            if vm.poll() is None:
                try:
                    with connect(tmp / "qmp", vm) as sock:
                        sock.settimeout(2)
                        Monitor(sock).shot(logdir / "failure.png")
                except (OSError, ValueError):
                    pass
                vm.terminate()
                vm.wait(timeout=15)


def check_guest(tty, qmp, out, diagnostics):
    reference = Image.open(ROOT / "branding/plymouth/splash.png").convert("RGB")
    start = time.monotonic()
    seen_splash = False
    while time.monotonic() - start < 360:
        if tty.expect([r"silen login:", pexpect.TIMEOUT], timeout=2) == 0:
            break
        if diagnostics:
            continue
        qmp.shot(out / "last-boot.png")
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
            guest("sudo journalctl -b --no-pager -p warning | tail -90; sudo tail -70 /var/log/lightdm/lightdm.log; "
                  "sudo tail -30 /var/log/lightdm/x-0.log; ls -a ~; tail -90 ~/.xsession-errors; "
                  "ps -eo pid,user,comm,args | grep -E 'instantwm|lightdm|Xorg' | head -45; wmctrl -lx; "
                  "ls -l /tmp/*instant*; ls -l /dev/dri; echo DONE", required=False)
            qmp.shot(out / "failure.png")
            raise RuntimeError(f"Guest command exited {status}: {command}\n{output}")
        return output

    guest("export DISPLAY=:0 XAUTHORITY=$HOME/.Xauthority; echo silen | sudo -S -v")
    guest("test -d /sys/firmware/efi && test \"$(uname -n)\" = silen && id")
    guest("uname -r; findmnt /; findmnt /run/initramfs/live; findmnt /run/rootfsbase; cat /proc/cmdline")
    if diagnostics:
        guest("grep -Fw rd.plymouth=0 /proc/cmdline && grep -Fw plymouth.enable=0 /proc/cmdline")
        guest("systemctl is-system-running --wait && systemctl is-active lightdm")
        tty.sendline("echo silen | sudo -S systemctl --no-block poweroff")
        return False
    guest("sudo journalctl -b -o short-monotonic --no-pager > /tmp/boot.journal; "
          "grep -Ei 'dmsquash|initrd-switch-root|plymouth|Mounted.*(sysroot|Root File System)|lightdm' /tmp/boot.journal | tail -90")
    guest("systemctl is-system-running --wait", required=False)
    guest("sudo journalctl -b -p err --no-pager | tail -70; sudo cat /var/log/lightdm/lightdm.log | tail -45; cat ~/.xsession-errors | tail -40", required=False)
    guest("systemctl --failed; systemctl --user --failed; loginctl list-sessions; getenforce")
    guest("cat /etc/os-release; rpm -q instantwm instantmenu instantcli; ins --version; instantwm --version")
    guest("rpm -V --nomtime instantwm instantmenu instantcli && command -v nmtui && rpm -q NetworkManager-wifi wpa_supplicant")
    guest("dnf5 repo list --enabled > /tmp/silen-repos && cat /tmp/silen-repos && "
          "grep -q '^fedora ' /tmp/silen-repos && grep -q '^updates ' /tmp/silen-repos")
    guest("for i in {1..40}; do instantwmctl status && break; sleep 1; done; instantwmctl status")
    guest("session_auth=$(systemctl --user show-environment | sed -n 's/^XAUTHORITY=//p'); "
          "if test -n \"$session_auth\"; then export XAUTHORITY=\"$session_auth\"; fi")
    guest("instantwmctl keybinds | grep -Ei 'xterm|thunar|ins launch|firefox'; xrandr --current; glxinfo -B")
    guest("systemctl is-active NetworkManager lightdm; pgrep -af '[p]olkit-mate-authentication-agent'; wpctl status")
    guest("nmcli -t device; ip -4 route; ip route show default | grep '^default'; getent ahostsv4 fedoraproject.org")
    guest("fastfetch && instantwmctl -j window list")
    qmp.shot(out / "desktop.png")
    qmp.key("meta_l", "ret")
    guest("for i in {1..30}; do wmctrl -lx | grep -i xterm && break; sleep 1; done; wmctrl -lx | grep -i xterm")
    qmp.shot(out / "terminal.png")
    qmp.key("meta_l", "d")
    guest("for i in {1..30}; do pgrep -x instantmenu && break; sleep 1; done; pgrep -ax instantmenu")
    time.sleep(1)
    qmp.shot(out / "launcher.png")
    for key in "firefox":
        qmp.key(key)
    qmp.key("ret")
    guest("for i in {1..80}; do wmctrl -lx | grep -i firefox && break; sleep 1; done; wmctrl -lx | grep -i firefox", 110)
    qmp.shot(out / "firefox.png")
    qmp.key("meta_l", "e")
    guest("for i in {1..30}; do wmctrl -lx | grep -i thunar && break; sleep 1; done; wmctrl -lx | grep -i thunar")
    qmp.shot(out / "files.png")
    guest("sudo journalctl -b -p err --no-pager | tail -80; systemctl --failed --no-legend; systemctl --user --failed --no-legend")
    guest("wpctl status; wpctl get-volume @DEFAULT_AUDIO_SINK@ && timeout 15 pw-play /usr/share/sounds/alsa/Front_Center.wav")
    # Start under the authenticated desktop session so polkit selects its graphical agent.
    guest("""printf '%s\\n' '#!/bin/sh' 'pkexec --disable-internal-agent /usr/bin/id -u > "$HOME/.polkit-result"' > ~/polkit-test; chmod 700 ~/polkit-test; instantwmctl spawn "$HOME/polkit-test" """)
    guest("for i in {1..30}; do wmctrl -lx | grep -Ei 'polkit|authenticate' && break; sleep 1; done; "
          "wmctrl -lx | grep -Ei 'polkit|authenticate'")
    qmp.shot(out / "polkit.png")
    for key in "silen":
        qmp.key(key)
    qmp.key("ret")
    guest("for i in {1..30}; do grep -qx 0 ~/.polkit-result && break; sleep 1; done; "
          "cat ~/.polkit-result; grep -qx 0 ~/.polkit-result")
    guest("systemctl is-system-running && systemctl --user is-system-running")
    tty.sendline("echo silen | sudo -S systemctl --no-block poweroff")
    print(f"Desktop checks passed. Splash frame matched: {seen_splash}", flush=True)
    return seen_splash


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("iso", type=Path)
    parser.add_argument("--diagnostics", action="store_true", help="boot the GRUB diagnostics entry and verify serial boot output")
    args = parser.parse_args()
    iso = args.iso.resolve(strict=True)
    if not iso.is_file() or iso.suffix != ".iso":
        parser.error("expected a regular ISO file")
    output = ROOT / "builder/output"
    evidence = Path(tempfile.mkdtemp(prefix="uefi-", dir=output))
    with tempfile.TemporaryDirectory(prefix="silen-qemu-") as private:
        run(iso, evidence, Path(private), args.diagnostics)
    checks = "Serial boot diagnostics" if args.diagnostics else "Desktop checks"
    (evidence / "result.txt").write_text(f"{checks} completed. Guest powered off and QEMU exited 0.\n")
    print("Guest powered off cleanly.", flush=True)
