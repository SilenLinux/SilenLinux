#!/usr/bin/env python3
import argparse
import base64
from contextlib import ExitStack, nullcontext
import fcntl
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import os
from pathlib import Path
import selectors
from shlex import quote
import shutil
import ssl
import subprocess
import tempfile
import time
import tomllib
from threading import Thread

parser = argparse.ArgumentParser(description="Boot and test the normal Silen live ISO")
parser.add_argument("ovmf_code", type=Path)
parser.add_argument("ovmf_vars", type=Path)
parser.add_argument("--usb", action="store_true", help="Boot the same ISO as a USB drive")
parser.add_argument("--graphics", action="store_true", help="Attach virtual graphics and sound devices")
parser.add_argument("--hello-package", type=Path, help="Local GNU Hello SPK archive")
parser.add_argument("--signed-repo", action="store_true", help="Test a signed HTTPS repository and dependency install")
args = parser.parse_args()
if args.signed_repo and not args.hello_package:
    parser.error("--signed-repo requires --hello-package")
project = Path(__file__).resolve().parents[1]
build_lock = os.open(project, os.O_RDONLY | os.O_DIRECTORY)
fcntl.flock(build_lock, fcntl.LOCK_SH)
out = project / "out"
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

graphics = []
if args.graphics:
    graphics = [
        "-vga", "none", "-device", "virtio-vga",
        "-audiodev", "none,id=audio", "-device", "intel-hda",
        "-device", "hda-duplex,audiodev=audio",
    ]


class PackageDownload(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/hello.spk":
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Length", str(len(package_data)))
        self.end_headers()
        self.wfile.write(package_data)


def test_repository(directory):
    class Assets(BaseHTTPRequestHandler):
        def do_GET(self):
            data = files.get(self.path)
            if data is None:
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    def openssl(*options):
        return subprocess.run(
            ["openssl", *options], cwd=directory, check=True, capture_output=True,
        ).stdout

    directory = Path(directory)
    openssl("genpkey", "-algorithm", "ED25519", "-out", "index-key.pem")
    public_key = openssl("pkey", "-in", "index-key.pem", "-pubout", "-outform", "DER")[-32:]
    openssl(
        "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
        "-noenc", "-keyout", "tls-key.pem", "-out", "cert.pem", "-days", "1",
        "-subj", "/CN=Silen VM fixture", "-addext", "subjectAltName=IP:10.0.2.2",
    )
    program = directory / "root/usr/bin/live-probe"
    program.parent.mkdir(parents=True)
    program.write_text("#!/usr/bin/bash\nexec hello\n")
    program.chmod(0o755)
    metadata = directory / "metadata.toml"
    metadata.write_text(
        'name = "live-probe"\nversion = "1.0"\nrelease = 1\narchitecture = "x86_64"\n'
        'description = "Live repository test"\nlicense = "MIT"\ndepends = ["hello"]\n'
    )
    subprocess.run([out / "work/spk", "pack", "metadata.toml", "root"], cwd=directory, check=True)

    server = HTTPServer(("127.0.0.1", 0), Assets)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(directory / "cert.pem", directory / "tls-key.pem")
    server.socket = context.wrap_socket(server.socket, server_side=True)
    address = f"https://10.0.2.2:{server.server_port}"
    subprocess.run([out / "work/spk", "verify", args.hello_package], check=True)
    hello = tomllib.loads(subprocess.check_output(
        ["tar", "--zstd", "-xOf", args.hello_package, "metadata.toml"], text=True,
    ))
    if hello["name"] != "hello":
        raise ValueError("The GNU Hello fixture needs a package named hello")
    probe = directory / "live-probe-1.0-1-x86_64.spk"
    files = {f"/{args.hello_package.name}": package_data, f"/{probe.name}": probe.read_bytes()}
    records = []
    for package, version, release, deps, filename in (
        ("hello", hello["version"], hello["release"], " ".join(hello.get("depends", [])), args.hello_package.name),
        ("live-probe", "1.0", "1", "hello", probe.name),
    ):
        digest = hashlib.sha256(files[f"/{filename}"]).hexdigest()
        records.append(
            f'name="{package}"\nversion="{version}"\nrelease="{release}"\narch="x86_64"\n'
            f'depends="{deps}"\nfilename="{filename}"\nsha256="{digest}"\nurl="{address}/{filename}"\n'
        )
    signed = "SPK1 1\n" + "\n".join(records)
    (directory / "unsigned").write_text(signed)
    signature = openssl("pkeyutl", "-sign", "-rawin", "-inkey", "index-key.pem", "-in", "unsigned")
    files["/index.signed"] = signature.hex().encode() + b"\n" + signed.encode()
    config = f'url = "{address}/index.signed"\npublic_key = "{public_key.hex()}"\n'
    Thread(target=server.serve_forever, daemon=True).start()
    return server, (directory / "cert.pem").read_bytes(), config.encode()


download = nullcontext()
if args.hello_package:
    package_data = args.hello_package.read_bytes()
    if not args.signed_repo:
        download = HTTPServer(("127.0.0.1", 0), PackageDownload)
        Thread(target=download.handle_request, daemon=True).start()

with download, tempfile.TemporaryDirectory(prefix="live-test-", dir=out / "work") as tmp, ExitStack() as fixtures:
    if args.signed_repo:
        repo_dir = fixtures.enter_context(tempfile.TemporaryDirectory(prefix="repo-", dir=tmp))
        server, cert, config = test_repository(repo_dir)
        fixtures.enter_context(server)
        fixtures.callback(server.shutdown)
    vars_file = shutil.copyfile(args.ovmf_vars, Path(tmp) / "vars.fd")
    with (
        (out / "logs" / log_name).open("wb") as log,
        subprocess.Popen(
            [
                "qemu-system-x86_64", "-machine", "q35", "-m", "2048",
                "-accel", "kvm" if os.access("/dev/kvm", os.R_OK | os.W_OK) else "tcg",
                "-smp", "2", "-display", "none", "-serial", "stdio",
                "-monitor", "none", "-drive",
                f"if=pflash,format=raw,readonly=on,file={args.ovmf_code.resolve()}",
                "-drive", f"if=pflash,format=raw,file={vars_file}",
                *boot_media, *graphics, "-nic",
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
                b'touch ~/live-test && rm ~/live-test && '
                b'sudo -n spk ls | grep -E "^glibc [0-9]" && ! sudo -n spk rm glibc && '
                b'! command -v gcc && ! command -v g++ && ! command -v clang && '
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
            if args.graphics:
                send(
                    b'grep -q "^virtio_gpu " /proc/modules && '
                    b'ls /dev/dri/card* && ls /dev/snd/controlC* && ls /dev/snd/pcmC*D*p && '
                    b'test "$(modinfo -F vermagic virtio_gpu | cut -d\' \' -f1)" = "$(uname -r)" && '
                    b'sudo -n spk ls | grep -F linux-firmware-graphics && '
                    b'printf "SILEN_DEVICES_%s\\n" OK'
                )
                expect(b"SILEN_DEVICES_OK", timeout=60)
            send(
                b'nm-online --quiet --timeout=30 && systemctl is-active NetworkManager && '
                b'! systemctl is-active --quiet systemd-networkd && '
                b'nmcli device status && nmcli device wifi list && '
                b'sudo -n systemctl start wpa_supplicant.service && '
                b'busctl --system --no-pager list | grep -F fi.w1.wpa_supplicant1 && '
                b'sudo -n spk ls | grep -F linux-firmware-wifi && '
                b'test -s /usr/lib/firmware/regulatory.db.p7s && '
                b'printf "SILEN_NM_%s\\n" OK'
            )
            expect(b"SILEN_NM_OK", timeout=60)
            send(b'stty rows 24 cols 80 && TERM=vt100 sudo -n nmtui')
            expect(b"Edit a connection", timeout=30)
            guest.stdin.write(b"\x1b")
            guest.stdin.flush()
            expect(b"$ ", timeout=30)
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
                if args.signed_repo:
                    command = (
                        f"echo {base64.b64encode(cert).decode()} | base64 -d > /tmp/repo-cert.pem && "
                        f"echo {base64.b64encode(config).decode()} | base64 -d > /tmp/repository.toml && "
                        "sudo -n install -m644 /tmp/repository.toml /etc/spk/repository.toml && "
                        "SSL_CERT_FILE=/tmp/repo-cert.pem spk sync && "
                        "spk ls -a && spk search hello && spk info hello && "
                        "sudo -n env SSL_CERT_FILE=/tmp/repo-cert.pem spk sync && "
                        "sudo -n env SSL_CERT_FILE=/tmp/repo-cert.pem spk get live-probe && "
                        "hello && live-probe && sudo -n spk ls && "
                        "! sudo -n spk rm hello && sudo -n spk rm live-probe && sudo -n spk rm hello && "
                        'test ! -e /usr/bin/hello && printf "SILEN_PACKAGE_%s\\n" OK'
                    )
                    send(command.encode())
                    expect(b"SILEN_PACKAGE_OK", timeout=60)
                else:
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

print("The live ISO passed the UEFI, login, D-Bus, logind, virtual terminal, overlay, tools, SPK, NetworkManager, DNS, reboot and poweroff checks.")
if args.graphics:
    print("The live ISO also detected the virtual DRM and HDA devices with matching kernel modules.")
if args.signed_repo:
    print("The live ISO also passed the signed HTTPS repository, DHCP, dependency installation and removal checks.")
elif args.hello_package:
    print("The live ISO also passed the DHCP, ping, HTTPS and local GNU Hello package checks.")
