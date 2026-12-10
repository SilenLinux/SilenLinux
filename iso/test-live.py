#!/usr/bin/env python3
import argparse
from contextlib import nullcontext
from http.server import BaseHTTPRequestHandler, HTTPServer
import os
from pathlib import Path
import selectors
from shlex import quote
import shutil
import subprocess
import tempfile
import time
from threading import Thread

parser = argparse.ArgumentParser(description="Boot and test the normal Silen live ISO")
parser.add_argument("ovmf_code", type=Path)
parser.add_argument("ovmf_vars", type=Path)
parser.add_argument("--usb", action="store_true", help="Boot the same ISO as a USB drive")
parser.add_argument("--hello-package", type=Path, help="Local GNU Hello SPK archive")
args = parser.parse_args()
out = Path(__file__).resolve().parents[1] / "out"
image = out / "iso" / "silen-linux-x86_64.iso"
subprocess.run(
    ["sha256sum", "-c", image.name + ".sha256"], cwd=image.parent, check=True
)

boot_media = ["-cdrom", str(image), "-boot", "d"]
log_name = "live-serial.log"
if args.usb:
    boot_media = [
        "-drive", f"if=none,id=live,format=raw,readonly=on,file={image}",
        "-device", "qemu-xhci",
        "-device", "usb-storage,drive=live,bootindex=1",
    ]
    log_name = "live-usb-serial.log"


class PackageDownload(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/hello.spk":
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Length", str(len(package_data)))
        self.end_headers()
        self.wfile.write(package_data)


download = nullcontext()
if args.hello_package:
    package_data = args.hello_package.read_bytes()
    download = HTTPServer(("127.0.0.1", 0), PackageDownload)
    Thread(target=download.handle_request, daemon=True).start()

with download, tempfile.TemporaryDirectory(prefix="live-test-", dir=out / "work") as tmp:
    vars_file = shutil.copyfile(args.ovmf_vars, Path(tmp) / "vars.fd")
    with (
        (out / "logs" / log_name).open("wb") as log,
        subprocess.Popen(
            [
                "qemu-system-x86_64", "-machine", "q35", "-m", "2048",
                "-smp", "2", "-display", "none", "-serial", "stdio",
                "-monitor", "none", "-drive",
                f"if=pflash,format=raw,readonly=on,file={args.ovmf_code.resolve()}",
                "-drive", f"if=pflash,format=raw,file={vars_file}",
                *boot_media, "-nic",
                "user,model=virtio-net-pci",
            ],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        ) as guest,
        selectors.DefaultSelector() as serial,
    ):
        serial.register(guest.stdout, selectors.EVENT_READ)
        pending = bytearray()

        def expect(message, timeout=180):
            deadline = time.monotonic() + timeout
            while message not in pending:
                if not serial.select(max(0, deadline - time.monotonic())):
                    raise RuntimeError(f"Timed out waiting for {message!r}. See {log.name}.")
                chunk = os.read(guest.stdout.fileno(), 8192)
                if not chunk:
                    raise RuntimeError(f"QEMU stopped early. See {log.name}.")
                log.write(chunk)
                log.flush()
                pending.extend(chunk)
            del pending[:pending.index(message) + len(message)]

        def send(command):
            guest.stdin.write(command + b"\n")
            guest.stdin.flush()

        def login():
            expect(b"silen login:")
            send(b"silen")
            expect(b"Password:")
            send(b"silen")
            expect(b"$ ")

        try:
            login()
            send(
                b'test "$(cat /proc/1/comm)" = systemd && '
                b'test "$(id -un)" = silen && test "$PWD" = /home/silen && '
                b'test "$(findmnt -no FSTYPE /)" = overlay && '
                b'touch ~/live-test && rm ~/live-test && sudo -n spk ls && '
                b'vim --version >/dev/null && nano --version >/dev/null && '
                b'tree --version && fastfetch --config /etc/xdg/fastfetch/config.jsonc && '
                b'printf "SILEN_LIVE_%s\\n" OK'
            )
            expect(b"SILEN_LIVE_OK")
            send(
                b'systemctl is-active dbus.service systemd-logind.service && '
                b'test -n "$XDG_SESSION_ID" && test "$XDG_RUNTIME_DIR" = /run/user/1000 && '
                b'test "$(loginctl show-session "$XDG_SESSION_ID" -p Name --value)" = silen && '
                b'busctl --user --no-pager list && '
                b'sudo -n grep -Eq "^root:[!*]" /etc/shadow && '
                b'sudo -n systemctl start getty@tty2.service && '
                b'systemctl is-active getty@tty1.service getty@tty2.service && '
                b'printf "SILEN_SESSION_%s\\n" OK'
            )
            expect(b"SILEN_SESSION_OK")
            send(
                b'printf "silen\\n" > live-test && tar -cf /tmp/live-test.tar live-test && '
                b'tar -tf /tmp/live-test.tar | grep -Fx live-test && '
                b'ps -p 1 -o comm= | grep -Fx systemd && less --version >/dev/null && '
                b'mkdir live-test-dir && cp live-test live-test-dir/copy && '
                b'mv live-test-dir/copy live-test-dir/moved && '
                b'find live-test-dir -name moved | grep -Fx live-test-dir/moved && '
                b'ls live-test-dir && (cd live-test-dir && pwd && cat moved) && '
                b'rm live-test-dir/moved && rmdir live-test-dir && '
                b'free && df / && lsblk && top -b -n1 >/dev/null && mount | grep -m1 overlay && '
                b'test -s /tmp/live-test.tar && diff live-test live-test && '
                b'xz -c live-test | xz -dc | cmp - live-test && '
                b'zstd -qc live-test | zstd -qdc | cmp - live-test && '
                b'rm live-test && printf "SILEN_TOOLS_%s\\n" OK'
            )
            expect(b"SILEN_TOOLS_OK")
            send(
                b'for attempt in {1..15}; do '
                b'if getent ahostsv4 kernel.org; then printf "SILEN_DNS_%s\\n" OK; break; fi; '
                b'sleep 1; done'
            )
            expect(b"SILEN_DNS_OK", timeout=60)
            if args.hello_package:
                send(
                    b'ip -4 address show scope global | grep -q "10.0.2.15/" && '
                    b'ping -c 1 -W 3 10.0.2.2 && curl -4 --fail --silent --show-error '
                    b'--retry 2 --retry-max-time 45 --connect-timeout 8 --max-time 15 '
                    b'https://www.kernel.org/releases.json -o /tmp/releases.json && '
                    b'printf "SILEN_HTTPS_%s\\n" OK'
                )
                expect(b"SILEN_HTTPS_OK", timeout=70)
                url = f"http://10.0.2.2:{download.server_port}/hello.spk"
                package_path = quote(f"/tmp/{args.hello_package.name}")
                command = (
                    f"curl -fsS {url} -o {package_path} && "
                    f"sudo -n spk get {package_path} && hello && sudo -n spk rm hello && "
                    'test ! -e /usr/bin/hello && printf "SILEN_PACKAGE_%s\\n" OK'
                )
                send(command.encode())
                expect(b"SILEN_PACKAGE_OK")
            send(b"sudo -n reboot")
            login()
            send(b"sudo -n poweroff")
            shutdown_output, _ = guest.communicate(timeout=90)
            log.write(shutdown_output)
            if guest.returncode:
                raise RuntimeError(f"QEMU exited with {guest.returncode}. See {log.name}.")
        finally:
            if guest.poll() is None:
                guest.kill()

print("The live ISO passed the UEFI, login, D-Bus, logind, virtual terminal, overlay, tools, SPK, DNS, reboot and poweroff checks.")
if args.hello_package:
    print("The live ISO also passed the DHCP, ping, HTTPS and local GNU Hello package checks.")
