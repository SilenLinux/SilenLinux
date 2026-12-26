#!/usr/bin/env python3
import argparse
import base64
from contextlib import ExitStack, nullcontext
import fcntl
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import selectors
from shlex import quote
import shutil
import socket
import ssl
import subprocess
import tempfile
import time
import tomllib
import wave
from threading import Thread

parser = argparse.ArgumentParser(description="Boot and test the normal Silen live ISO")
parser.add_argument("ovmf_code", type=Path)
parser.add_argument("ovmf_vars", type=Path)
parser.add_argument("--usb", action="store_true", help="Boot the same ISO as a USB drive")
parser.add_argument("--graphics", action="store_true", help="Attach virtual graphics and sound devices")
parser.add_argument("--desktop", action="store_true", help="Log into COSMIC and capture the virtual display")
parser.add_argument("--virgl", action="store_true", help="Use QEMU's GTK display with accelerated virtio graphics")
parser.add_argument("--audio-probe", type=Path, help="Play a local PipeWire tone generator and check the HDA capture")
parser.add_argument("--x11-probe", type=Path, help="Draw a window using a local Silen X11 test program")
parser.add_argument("--profile", choices=("standard", "nvidia", "nvidia-legacy"), default="standard")
parser.add_argument("--memory", type=int, default=2048, help="Guest memory in MiB")
parser.add_argument("--hello-package", type=Path, help="Local GNU Hello SPK archive")
parser.add_argument("--signed-repo", action="store_true", help="Test a signed HTTPS repository and dependency install")
parser.add_argument("--panel-probe", action="store_true", help="Click through the default panel and dock at 1280x800")
parser.add_argument("--settings-pages", action="store_true", help="Capture COSMIC settings pages for review")
parser.add_argument("--public-repo", action="store_true", help="Install programs from the ISO's official signed repository")
args = parser.parse_args()
if args.signed_repo and not args.hello_package:
    parser.error("--signed-repo requires --hello-package")
if args.panel_probe and not args.desktop:
    parser.error("--panel-probe requires --desktop")
if args.settings_pages and not args.desktop:
    parser.error("--settings-pages requires --desktop")
if args.memory < 1024:
    parser.error("--memory must be at least 1024 MiB")
if args.audio_probe and not (args.graphics or args.desktop):
    parser.error("--audio-probe requires --graphics or --desktop")
if args.x11_probe and not args.desktop:
    parser.error("--x11-probe requires --desktop")
if args.virgl and not args.desktop:
    parser.error("--virgl requires --desktop")
project = Path(__file__).resolve().parents[1]
build_lock = os.open(project, os.O_RDONLY | os.O_DIRECTORY)
fcntl.flock(build_lock, fcntl.LOCK_SH)
out = project / "out"
variant = "" if args.profile == "standard" else f"-{args.profile}"
image_dir = {
    "standard": "silen-iso",
    "nvidia": "nvidia-iso",
    "nvidia-legacy": "nvidia-legacy",
}[args.profile]
image = out / image_dir / f"silen-linux{variant}-x86_64.iso"
subprocess.run(
    ["sha256sum", "-c", image.name + ".sha256"], cwd=image.parent, check=True
)

boot_media = ["-cdrom", str(image), "-boot", "d", "-device", "qemu-xhci"]
log_name = f"live{variant}-serial.log"
if args.usb:
    boot_media = [
        "-drive", f"if=none,id=live,format=raw,readonly=on,file={image}",
        "-device", "qemu-xhci",
        "-device", "usb-storage,drive=live,bootindex=1",
    ]
    log_name = f"live{variant}-usb-serial.log"

graphics = []
if args.graphics or args.desktop:
    gpu = "virtio-vga-gl" if args.virgl else "virtio-vga"
    capture = out / "logs" / f"live{variant}-playback.wav"
    backend = f"wav,id=audio,path={capture}" if args.audio_probe else "none,id=audio"
    graphics = [
        "-vga", "none", "-device", gpu,
        "-audiodev", backend, "-device", "intel-hda",
        "-device", "hda-duplex,audiodev=audio",
    ]

if args.panel_probe:
    if not args.usb:
        graphics.extend(["-device", "qemu-xhci"])
    graphics.extend(["-device", "usb-tablet"])


class PackageDownload(BaseHTTPRequestHandler):
    def do_GET(self):
        data = download_files.get(self.path)
        if data is None:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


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
download_files = {}
if args.hello_package:
    package_data = args.hello_package.read_bytes()
    if not args.signed_repo:
        download_files["/hello.spk"] = package_data
if args.x11_probe:
    download_files["/x11-probe"] = args.x11_probe.read_bytes()
if args.audio_probe:
    download_files["/tone"] = args.audio_probe.read_bytes()
if download_files:
    download = HTTPServer(("127.0.0.1", 0), PackageDownload)
    Thread(target=download.serve_forever, daemon=True).start()

with download, tempfile.TemporaryDirectory(prefix="live-test-", dir=out / "work") as tmp, ExitStack() as fixtures:
    if download_files:
        fixtures.callback(download.shutdown)
    if args.signed_repo:
        repo_dir = fixtures.enter_context(tempfile.TemporaryDirectory(prefix="repo-", dir=tmp))
        server, cert, config = test_repository(repo_dir)
        fixtures.enter_context(server)
        fixtures.callback(server.shutdown)
    vars_file = shutil.copyfile(args.ovmf_vars, Path(tmp) / "vars.fd")
    monitor_path = Path(tmp) / "qmp"
    monitor_args = ["-qmp", f"unix:{monitor_path},server=on,wait=off"] if args.desktop else []
    with (
        (out / "logs" / log_name).open("wb") as log,
        subprocess.Popen(
            [
                "qemu-system-x86_64", "-machine", "q35", "-m", str(args.memory),
                "-accel", "kvm" if os.access("/dev/kvm", os.R_OK | os.W_OK) else "tcg",
                "-smp", "2", "-display", "gtk,gl=on" if args.virgl else "none", "-serial", "stdio",
                "-monitor", "none", "-drive",
                f"if=pflash,format=raw,readonly=on,file={args.ovmf_code.resolve()}",
                "-drive", f"if=pflash,format=raw,file={vars_file}",
                *boot_media, *graphics, *monitor_args, "-nic",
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

        def check(command, label, timeout=60):
            send((command + f' && printf "SILEN_{label}_%s\\n" OK').encode())
            expect(f"SILEN_{label}_OK".encode(), timeout=timeout)

        def public_repository():
            check(
                'test -s /etc/spk/repository.toml && '
                'grep -Fx \'url = "https://github.com/SilenLinux/packages/releases/latest/download/index.signed"\' '
                '/etc/spk/repository.toml && sudo -n test ! -f /var/cache/spk/index.signed && '
                'sudo -n test ! -d /var/cache/spk/packages && sudo -n spk sync && '
                'spk ls -a && spk search neovim && spk info neovim && '
                'sudo -n spk ls > /tmp/installed && '
                '(for pkg in ncurses fastfetch vim nano tree; do grep "^$pkg " /tmp/installed || exit 1; done)',
                "PUBLIC_INDEX", 100,
            )
            for package, binary in (("hello", "hello"), ("htop", "htop"), ("btop", "btop"),
                                    ("neovim", "nvim"), ("ripgrep", "rg"), ("fzf", "fzf")):
                install = f"sudo -n spk get {package}"
                if package == "neovim":
                    install = (
                        "TERM=xterm-256color LANG=C.UTF-8 script -qec 'sudo -n spk get neovim' /tmp/spk-pulsar && "
                        "grep -aFq 'spk / pulsar' /tmp/spk-pulsar && grep -aFq 'Total downloaded' /tmp/spk-pulsar && "
                        "grep -aEq 'Installed [0-9]+ package' /tmp/spk-pulsar"
                    )
                check(f'{install} && {binary} --version && sudo -n spk ls | grep "^{package} "',
                      package.upper(), 180)
            check(
                'sudo -n spk rm hello && test ! -e /usr/bin/hello && sudo -n spk get hello && hello && '
                '! sudo -n spk get hello && ! sudo -n spk get silen-missing-package && '
                'sudo -n spk rm hello && ! sudo -n spk rm ncurses',
                "PUBLIC_REMOVE",
            )

        def wifi():
            send(
                b'(set -e; busctl --system call org.freedesktop.NetworkManager /org/freedesktop/NetworkManager '
                b'org.freedesktop.NetworkManager GetPermissions >/dev/null; '
                b'if sudo -n -u nobody busctl --system call org.freedesktop.NetworkManager /org/freedesktop/NetworkManager '
                b'org.freedesktop.NetworkManager GetPermissions >/tmp/denied 2>&1; then exit 1; fi; '
                b'grep -Ei "denied|not allowed|rejected" /tmp/denied; '
                b'sudo -n modprobe mac80211_hwsim radios=2; '
                b'for attempt in {1..30}; do '
                b'mapfile -t radios < <(nmcli -t -f DEVICE,TYPE,STATE device | sed -n "s/:wifi:disconnected$//p" | grep -v :); '
                b'if (( ${#radios[@]} == 2 )); then break; fi; sleep 1; done; '
                b'nmcli device; rfkill list; test "${#radios[@]}" = 2; '
                b'systemctl is-active wpa_supplicant; '
                b'busctl --system --no-pager status fi.w1.wpa_supplicant1; '
                b'ap=${radios[0]}; sta=${radios[1]}; key=$(cat /proc/sys/kernel/random/uuid); '
                b'nmcli con add type wifi ifname "$ap" con-name test-ap ssid SilenVM wifi.mode ap '
                b'wifi.band bg wifi.channel 1 wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$key" '
                b'ipv4.method manual ipv4.addresses 192.0.2.1/24 ipv6.method disabled; '
                b'nmcli -w 20 con up test-ap; '
                b'for attempt in {1..5}; do '
                b'if nmcli -g SSID dev wifi list ifname "$sta" --rescan yes | grep -Fx SilenVM; then break; fi; sleep 1; done; '
                b'nmcli -g SSID dev wifi list ifname "$sta" --rescan no | grep -Fx SilenVM; '
                b'nmcli con add type wifi ifname "$sta" con-name test-client ssid SilenVM '
                b'wifi-sec.key-mgmt wpa-psk wifi-sec.psk "$key" '
                b'ipv4.method manual ipv4.addresses 192.0.2.2/24 ipv6.method disabled; '
                b'nmcli -w 25 con up test-client; nmcli -t -f ACTIVE,SSID dev wifi list ifname "$sta" --rescan no | grep -Fx yes:SilenVM; '
                b'nmcli con delete test-client test-ap; printf "SILEN_RADIOS_%s\\n" OK)'
            )
            try:
                expect(b"SILEN_RADIOS_OK", timeout=110)
            except RuntimeError:
                send(
                    b'nmcli dev; sudo -n journalctl -b --no-pager -u NetworkManager -u wpa_supplicant -n 80; '
                    b'sudo -n dmesg | tail -50; printf "SILEN_RADIOS_%s\\n" END'
                )
                expect(b"SILEN_RADIOS_END", timeout=30)
                raise

        def auto_login():
            check('(for i in {1..75}; do '
                  'active=$(loginctl show-seat seat0 -p ActiveSession --value); '
                  'if test "$(loginctl show-session "$active" -p TTY --value)" = tty1 && '
                  'test "$(loginctl show-session "$active" -p Name --value)" = silen && '
                  'pgrep -u 1000 -x cosmic-comp >/dev/null; then exit 0; fi; '
                  'sleep 2; done; loginctl list-sessions; tail -50 "$XDG_RUNTIME_DIR/cosmic.log"; exit 1)',
                  "AUTO_LOGIN", 165)

        def desktop():
            def receive():
                while True:
                    line = stream.readline()
                    if not line:
                        raise RuntimeError("The QEMU monitor closed the connection.")
                    message = json.loads(line)
                    if "event" not in message:
                        return message

            def monitor(command, **arguments):
                request = {"execute": command, "arguments": arguments}
                stream.write(json.dumps(request).encode() + b"\n")
                reply = receive()
                if "return" not in reply:
                    raise RuntimeError(f"QEMU monitor command {command} failed with {reply}")

            def keys(sequence):
                for key in sequence:
                    monitor("human-monitor-command", **{"command-line": f"sendkey {key}"})
                    time.sleep(0.35)

            def click(x, y):
                monitor("input-send-event", events=[
                    {"type": "abs", "data": {"axis": axis, "value": point * 32767 // size}}
                    for axis, point, size in (("x", x, 1280), ("y", y, 800))
                ])
                time.sleep(0.7)
                for down in (True, False):
                    monitor("input-send-event", events=[
                        {"type": "btn", "data": {"button": "left", "down": down}}
                    ])
                    time.sleep(0.2)

            def screenshot(label):
                image_path = out / "logs" / f"live{variant}-{label}.ppm"
                try:
                    monitor("screendump", filename=str(image_path))
                except RuntimeError as error:
                    if not args.virgl:
                        raise
                    print(f"QEMU could not save the GTK display at {label}. {error}")
                    return
                if image_path.stat().st_size < 4096:
                    raise RuntimeError(f"The QEMU screenshot is incomplete. See {image_path}.")

            def failure_screenshot(label):
                try:
                    screenshot(label)
                except RuntimeError as error:
                    print(error)

            with socket.socket(socket.AF_UNIX) as connection:
                connection.settimeout(15)
                connection.connect(str(monitor_path))
                with connection.makefile("rwb", buffering=0) as stream:
                    receive()
                    monitor("qmp_capabilities")
                    check('systemctl --user is-active systemd-tmpfiles-setup.service && '
                          'test -d "$HOME/.local/share"', "USER_DATA")
                    keys(("ctrl-alt-f2",))
                    check('ps -t tty2 -o comm= | grep -Fx agetty', "TTY2_GETTY")
                    keys((*"silen", "ret"))
                    time.sleep(2)
                    keys((*"silen", "ret"))
                    time.sleep(2)
                    keys((*"nmtui", "ret"))
                    send(b'for i in {1..15}; do if pgrep -t tty2 -x nmtui; then printf "SILEN_TUI_%s\\n" OK; break; fi; sleep 1; done')
                    expect(b"SILEN_TUI_OK", timeout=25)
                    time.sleep(1)
                    screenshot("nmtui")
                    time.sleep(1)
                    keys(("esc",))
                    time.sleep(1)
                    keys((*"exit", "ret"))
                    keys(("ctrl-alt-f1",))
                    screenshot("tty1")
                    send(
                        b'for attempt in {1..90}; do '
                        b'for display in "$XDG_RUNTIME_DIR"/wayland-*; do '
                        b'if pgrep -u 1000 -x cosmic-comp >/dev/null && '
                        b'pgrep -u 1000 -x cosmic-panel >/dev/null && '
                        b'pgrep -u 1000 -x cosmic-session >/dev/null && '
                        b'pgrep -u 1000 -f "^(/usr/bin/)?cosmic-settings-daemon( |$)" >/dev/null && '
                        b'pgrep -u 1000 -x cosmic-bg >/dev/null && '
                        b'pgrep -u 1000 -x cosmic-notifica >/dev/null && '
                        b'pgrep -u 1000 -f "^(/usr/bin/)?cosmic-applet-network" >/dev/null && '
                        b'pgrep -u 1000 -x Xwayland >/dev/null && '
                        b'pgrep -u 1000 -x wireplumber >/dev/null && '
                        b'pgrep -u 1000 -x pipewire >/dev/null && '
                        b'test -S "$display" && '
                        b'systemctl --user show-environment | grep -q "^WAYLAND_DISPLAY=" && '
                        b'test -S "$XDG_RUNTIME_DIR/pulse/native" && '
                        b'wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | grep -Fq \'media.class = "Audio/Sink"\'; '
                        b'then printf "SILEN_DESKTOP_%s\\n" OK; break 2; fi; done; '
                        b'sleep 1; done'
                    )
                    try:
                        expect(b"SILEN_DESKTOP_OK", timeout=180)
                    except RuntimeError:
                        send(
                            b'tail -n 50 "$XDG_RUNTIME_DIR/cosmic.log"; loginctl --no-pager list-sessions; '
                            b'sudo -n journalctl -b --no-pager _COMM=cosmic-session -n 60; '
                            b'sudo -n journalctl -b --no-pager -t cosmic-comp -n 120; '
                            b'sudo -n journalctl -b --no-pager -t wireplumber | grep -Ei "alsa|card[0-9]" | tail -n 60; '
                            b'sudo -n journalctl -b -k --no-pager | grep -E "cosmic|Xwayland|segfault" | tail -n 20; '
                            b'systemctl --user show-environment | grep -E "^(DISPLAY|WAYLAND_DISPLAY|XDG_SESSION_TYPE)="; '
                            b'pgrep -a -u 1000 "cosmic|Xwayland"; '
                            b'ls -l "$XDG_RUNTIME_DIR"/wayland-* /tmp/.X11-unix; '
                            b'printf "SILEN_JOURNAL_%s\\n" END'
                        )
                        expect(b"SILEN_JOURNAL_END", timeout=30)
                        failure_screenshot("desktop-failure")
                        raise
                    send(
                        b'active=$(loginctl show-seat seat0 -p ActiveSession --value); '
                        b'loginctl show-session "$active" -p TTY -p Name -p Active -p Seat; '
                        b'test "$(loginctl show-session "$active" -p TTY --value)" = tty1 && '
                        b'test "$(loginctl show-session "$active" -p Name --value)" = silen && '
                        b'test "$(loginctl show-session "$active" -p Active --value)" = yes && '
                        b'test -r /dev/dri/renderD128 && test -w /dev/dri/renderD128 && '
                        b'systemctl --user show-environment | grep -Fx XDG_SESSION_TYPE=wayland && '
                        b'printf "SILEN_SEAT_%s\\n" OK'
                    )
                    expect(b"SILEN_SEAT_OK", timeout=20)
                    send(
                        b'wpctl status; loginctl --no-pager seat-status seat0; '
                        b'id; pgrep -a Xwayland; ls -la /tmp/.X11-unix /dev/dri /dev/snd; '
                        b'systemctl --user show-environment | grep -E "^(DISPLAY|WAYLAND_DISPLAY|XDG_SESSION_TYPE)="; '
                        b'sudo -n journalctl -b --no-pager -t cosmic-comp -n 120; '
                        b'sudo -n journalctl -b --no-pager -t wireplumber | grep -Ei "alsa|card[0-9]" | tail -n 60; '
                        b'printf "SILEN_GRAPHICS_JOURNAL_%s\\n" END'
                    )
                    expect(b"SILEN_GRAPHICS_JOURNAL_END", timeout=30)
                    send(b'pgrep -a -u 1000 -f "cosmic-|portal"; cat "$XDG_RUNTIME_DIR/cosmic.log" | tail -30')
                    time.sleep(4)
                    check(
                        '(for app in cosmic-app-list cosmic-panel-button cosmic-applet-time cosmic-applet-audio '
                        'cosmic-applet-network cosmic-applet-notifications cosmic-applet-power cosmic-applet-status-area; '
                        'do pgrep -u 1000 -f "^(/usr/bin/)?$app( |$)" || exit 1; done) && '
                        'nmcli -t -f TYPE,STATE device | grep "^ethernet:connected" && '
                        'wpctl set-volume @DEFAULT_AUDIO_SINK@ 42% && '
                        '(for i in {1..15}; do volume=$(wpctl get-volume @DEFAULT_AUDIO_SINK@) || exit 1; '
                        'echo "$volume"; test "$volume" = "Volume: 0.42" && exit 0; sleep 1; done; exit 1) && '
                        'busctl --user --no-pager introspect org.freedesktop.portal.Desktop '
                        '/org/freedesktop/portal/desktop | grep org.freedesktop.portal.FileChooser',
                        "PANEL",
                    )
                    check(
                        'gio mime inode/directory | grep -F com.system76.CosmicFiles.desktop && '
                        'gio mime text/plain | grep -F com.system76.CosmicEdit.desktop && '
                        'touch "$HOME/silen-trash-test" && gio trash "$HOME/silen-trash-test" && '
                        'test ! -e "$HOME/silen-trash-test" && '
                        'test -f "$HOME/.local/share/Trash/files/silen-trash-test" && '
                        '(for i in {1..20}; do gio list trash:/// > /tmp/trash-list; '
                        'grep -Fx silen-trash-test /tmp/trash-list && exit 0; sleep 1; done; '
                        'gio trash --list; systemctl --user status gvfs-daemon --no-pager; exit 1) && '
                        'pgrep -u 1000 -f "^/usr/libexec/xdg-desktop-portal-cosmic" && '
                        'pgrep -u 1000 -x cosmic-osd',
                        "INTEGRATION",
                    )
                    time.sleep(3)
                    screenshot("panel")
                    if args.panel_probe:
                        for label, x in (("clock", 640), ("sound", 1156), ("network", 1190),
                                         ("notifications", 1225), ("power", 1260)):
                            click(x, 15)
                            time.sleep(7)
                            screenshot(label)
                            time.sleep(1)
                            click(300, 600)
                            time.sleep(2)
                        click(640, 764)
                        time.sleep(10)
                        check('pgrep -a -u 1000 -f "^(/usr/bin/)?cosmic-files( |$)"', "DOCK")
                        screenshot("dock-files")
                        time.sleep(1)
                        keys(("alt-f4",))
                        time.sleep(3)
                    prompt_check = (
                        r"""actual=$(printf "%s" "${PS1@P}" | sed -E 's/[\x01\x02]|\x1b\[[0-9;]*m//g'); """
                        'printf "%s\\n" "$actual" > /tmp/silen-terminal-prompt; '
                        'test "$actual" = "silen@silen:~\\$ " && touch ~/silen-terminal'
                    )
                    send((
                        f"printf '%s\\n' {quote(prompt_check)} > /tmp/prompt-check; "
                        'export WAYLAND_DISPLAY="$(systemctl --user show-environment | sed -n s/^WAYLAND_DISPLAY=//p)"; '
                        '/usr/bin/cosmic-term --no-daemon -w "$HOME" >/tmp/silen-terminal.log 2>&1 &'
                    ).encode())
                    send(
                        b'for attempt in {1..45}; do '
                        b'if pgrep -u 1000 -x cosmic-term >/dev/null; then '
                        b'printf "SILEN_TERMINAL_%s\\n" STARTED; break; fi; sleep 1; done; '
                        b'tail -n 40 /tmp/silen-terminal.log'
                    )
                    expect(b"SILEN_TERMINAL_STARTED", timeout=55)
                    time.sleep(8)
                    keys(("dot", "spc", "slash", *"tmp", "slash", *"prompt", "minus", *"check", "ret"))
                    send(
                        b'for attempt in {1..20}; do '
                        b'if test -f /home/silen/silen-terminal; then '
                        b'cat /tmp/silen-terminal-prompt; printf "SILEN_TERMINAL_%s\\n" OK; break; fi; sleep 1; done'
                    )
                    try:
                        expect(b"SILEN_TERMINAL_OK", timeout=30)
                    except RuntimeError:
                        failure_screenshot("terminal-failure")
                        raise
                    screenshot("terminal")
                    check(
                        'cosmic-randr list --kdl | grep -E \'^output ".+" enabled=#true\' && '
                        'mkdir -p /tmp/desktop-entries && '
                        'cp /usr/share/applications/com.system76.CosmicEdit.desktop /tmp/desktop-entries/ && '
                        'update-desktop-database /tmp/desktop-entries && '
                        'grep "^text/plain=.*CosmicEdit" /tmp/desktop-entries/mimeinfo.cache',
                        "SETTINGS_HELPERS",
                    )
                    keys(("f11",))
                    time.sleep(6)
                    keys((*"nmtui", "ret"))
                    send(b'for i in {1..15}; do if ps -u silen -o tty=,comm= | grep -E "pts/[0-9]+ +nmtui$"; then printf "SILEN_GUI_TUI_%s\\n" OK; break; fi; sleep 1; done')
                    try:
                        expect(b"SILEN_GUI_TUI_OK", timeout=25)
                    except RuntimeError:
                        failure_screenshot("terminal-nmtui-failure")
                        raise
                    time.sleep(3)
                    screenshot("terminal-nmtui")
                    keys(("esc", "f11"))
                    time.sleep(1)
                    keys(("meta_l-slash",))
                    send(
                        b'for i in {1..20}; do if pgrep -u 1000 -x cosmic-launcher && pgrep -u 1000 -x pop-launcher; '
                        b'then printf "SILEN_LAUNCHER_%s\\n" OK; break; fi; sleep 1; done'
                    )
                    expect(b"SILEN_LAUNCHER_OK", timeout=30)
                    keys("terminal")
                    time.sleep(3)
                    screenshot("launcher")
                    keys(("esc",))
                    time.sleep(2)
                    for key, app in (("meta_l-a", "cosmic-app-library"), ("meta_l-w", "cosmic-workspaces")):
                        keys((key,))
                        time.sleep(6)
                        check(f'pgrep -a -u 1000 -f "^(/usr/bin/)?{app}( |$)"', app[7:].upper().replace("-", "_"))
                        screenshot(app)
                        time.sleep(1)
                        keys(("esc",))
                        time.sleep(2)
                    for app in ("cosmic-files", "cosmic-edit", "cosmic-settings"):
                        send(f'{app} >/tmp/{app}.log 2>&1 &'.encode())
                        time.sleep(9)
                        check(f'tail -20 /tmp/{app}.log && pgrep -a -u 1000 -f "^(/usr/bin/)?{app}( |$)"', app[7:].upper())
                        screenshot(app)
                        time.sleep(1)
                    if args.settings_pages:
                        check(
                            'cosmic-settings appearance export /tmp/current.ron && '
                            'test -s /tmp/current.ron && cosmic-settings appearance import /tmp/current.ron',
                            "THEME",
                        )
                        for page in ("appearance", "displays", "desktop", "dock", "panel", "workspaces",
                                     "keyboard", "mouse", "touchpad", "network", "sound", "power",
                                     "bluetooth", "date-time", "accessibility", "about"):
                            check(f'cosmic-settings {page} && pgrep -u 1000 -f "^(/usr/bin/)?cosmic-settings( |$)"',
                                  "PAGE_" + page.upper().replace("-", "_"))
                            time.sleep(7 if page == "displays" else 4)
                            screenshot(f"settings-{page}")
                            time.sleep(1)
                    keys(("alt-tab",))
                    time.sleep(4)
                    screenshot("switch")
                    if args.x11_probe:
                        url = f"http://10.0.2.2:{download.server_port}/x11-probe"
                        send(
                            f"curl -fsS --retry 3 {url} -o /tmp/x11-probe && "
                            "chmod 755 /tmp/x11-probe && "
                            "export DISPLAY=\"$(systemctl --user show-environment | sed -n 's/^DISPLAY=//p')\" && "
                            "if [ -z \"$DISPLAY\" ]; then for socket in /tmp/.X11-unix/X*; do "
                            "if [ -S \"$socket\" ]; then export DISPLAY=:\"${socket##*X}\"; break; fi; done; fi; "
                            "/tmp/x11-probe >/tmp/silen-x11.log 2>&1 &".encode()
                        )
                        send(
                            b'for attempt in {1..30}; do '
                            b'if grep -F "XWayland window mapped" /tmp/silen-x11.log; then '
                            b'printf "SILEN_X11_%s\\n" OK; break; fi; sleep 1; done; '
                            b'cat /tmp/silen-x11.log'
                        )
                        try:
                            expect(b"SILEN_X11_OK", timeout=40)
                        except RuntimeError:
                            failure_screenshot("x11-failure")
                            raise
                    time.sleep(3)
                    screenshot("desktop")
                    send(
                        b'busctl --user call com.system76.CosmicSession /com/system76/CosmicSession '
                        b'com.system76.CosmicSession Exit && '
                        b'for attempt in {1..35}; do '
                        b'if ! pgrep -u 1000 -x cosmic-comp >/dev/null; then '
                        b'printf "SILEN_LOGOUT_%s\\n" OK; break; fi; sleep 1; done'
                    )
                    expect(b"SILEN_LOGOUT_OK", timeout=50)
                    check('(for i in {1..20}; do '
                          'if pgrep -x greetd >/dev/null && pgrep -x cosmic-greeter >/dev/null && '
                          '! pgrep -u 1000 -x cosmic-comp >/dev/null; then exit 0; fi; sleep 1; done; '
                          'ps -t tty1 -o user,comm=; pgrep -a greetd; pgrep -a cosmic-greeter; exit 1)',
                          "LOGOUT_GREETER", 30)
                    screenshot("logout-login")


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
                b'tree --version && '
                b'test -f /etc/xdg/fastfetch/config.jsonc && '
                b'test -f /usr/share/fastfetch/silen.txt && '
                b'test -f /usr/share/fonts/jetbrains-mono/JetBrainsMono-Regular.ttf && '
                b'test -f /usr/share/fonts/jetbrains-mono-nerd/JetBrainsMonoNerdFont-Regular.ttf && '
                b'test -f /usr/share/fonts/noto/NotoSansMono-Regular.ttf && '
                b'test -f /etc/fonts/conf.d/60-silen-monospace.conf && '
                b'fc-list :charset=2591 family | grep -Eq "JetBrainsMono Nerd Font|JetBrains Mono|Noto Sans Mono|DejaVu Sans Mono" && '
                b'fc-match -f "%{family}\\n" monospace | grep -Eq "JetBrainsMono Nerd Font|JetBrainsMono NF|JetBrains Mono|Noto Sans Mono|DejaVu Sans Mono" && '
                b'logo_line=$(sed -n "3p" /usr/share/fastfetch/silen.txt | sed -r "s/\\x1B\\[[0-9;]*[mK]//g") && '
                b'fastfetch | sed -r "s/\\x1B\\[[0-9;]*[mK]//g" | grep -Fq "$logo_line" && '
                b'fastfetch --config /etc/xdg/fastfetch/config.jsonc | sed -r "s/\\x1B\\[[0-9;]*[mK]//g" | grep -Fq "$logo_line" && '
                b'printf "SILEN_LIVE_%s\\n" OK'
            )
            expect(b"SILEN_LIVE_OK")
            session_check = (
                b'systemctl is-active dbus.service systemd-logind.service && '
                b'test "$LANG" = C.UTF-8 && locale -a | grep -Fx C.utf8 && '
                b'test "$(locale charmap)" = UTF-8 && '
                b'test -n "$XDG_SESSION_ID" && test "$XDG_RUNTIME_DIR" = /run/user/1000 && '
                b'test "$(loginctl show-session "$XDG_SESSION_ID" -p Name --value)" = silen && '
                b'busctl --user --no-pager list && '
                b'sudo -n grep -Eq \'^root:\\$6\\$silen-root\\$\' /etc/shadow && '
                b'systemctl is-enabled cosmic-greeter.service && '
                b'systemctl is-active getty@tty2.service && '
                b'! systemctl is-active getty@tty1.service && '
            )
            if args.graphics or args.desktop:
                session_check += b'systemctl is-active cosmic-greeter.service && '
            session_check += b'printf "SILEN_SESSION_%s\\n" OK'
            send(session_check)
            expect(b"SILEN_SESSION_OK")
            if args.desktop:
                auto_login()
            user_prompt = quote(r'printf "%s\n" "${PS1@P}"; test "${PS1@P}" = "silen@silen:~\$ "')
            root_prompt = quote(r'printf "%s\n" "${PS1@P}"; test "${PS1@P}" = "root@silen:~# "')
            check('test "$HOSTNAME" = silen && test "$(cat /etc/hostname)" = silen && '
                  'getent hosts silen | grep "^127.0.1.1 " && '
                  f'NO_COLOR=1 bash -ic {user_prompt} && sudo -n -i env NO_COLOR=1 bash -ic {root_prompt}',
                  "PROMPTS")

            send(
                b'printf "silen\\n" > live-test && tar -cf /tmp/live-test.tar live-test && '
                b'tar -tf /tmp/live-test.tar | grep -Fx live-test && '
                b'ps -p 1 -o comm= | grep -Fx systemd && less --version >/dev/null && '
                b'mkdir live-test-dir && cp live-test live-test-dir/copy && '
                b'mv live-test-dir/copy live-test-dir/moved && '
                b'find live-test-dir -name moved | grep -Fx live-test-dir/moved && '
                b'ls live-test-dir && (cd live-test-dir && pwd && cat moved) && '
                b'rm live-test-dir/moved && rmdir live-test-dir && '
                b'lspci -nnk && lsusb && lsmod && '
                b'free && df / && lsblk && top -b -n1 >/dev/null && mount | grep -m1 overlay && '
                b'test -s /tmp/live-test.tar && diff live-test live-test && '
                b'xz -c live-test | xz -dc | cmp - live-test && '
                b'zstd -qc live-test | zstd -qdc | cmp - live-test && '
                b'rm live-test && printf "SILEN_TOOLS_%s\\n" OK'
            )
            expect(b"SILEN_TOOLS_OK")
            if args.graphics or args.desktop:
                send(
                    b'grep -q "^virtio_gpu " /proc/modules && '
                    b'ls /dev/dri/card* && ls /dev/snd/controlC* && ls /dev/snd/pcmC*D*p && '
                    b'test "$(modinfo -F vermagic virtio_gpu | cut -d\' \' -f1)" = "$(uname -r)" && '
                    b'sudo -n spk ls | grep -F linux-firmware-graphics && '
                    b'printf "SILEN_DEVICES_%s\\n" OK'
                )
                expect(b"SILEN_DEVICES_OK", timeout=60)
            if args.profile == "standard":
                send(
                    b'test ! -e /usr/share/glvnd/egl_vendor.d/10_nvidia.json && '
                    b'test ! -e /usr/bin/nvidia-smi && ! sudo -n spk ls | grep "^nvidia" && '
                    b'test ! -e /usr/lib/gbm/nvidia-drm_gbm.so && '
                    b'test ! -e /usr/lib/modprobe.d/silen-nvidia.conf && '
                    b'printf "SILEN_PROFILE_%s\\n" OK'
                )
            else:
                series = "610" if args.profile == "nvidia" else "580"
                send(
                    (
                        'driver="$(modinfo -F version nvidia_drm)" && '
                        f'[[ "$driver" == {series}.* ]] && '
                        'test "$(modinfo -F vermagic nvidia_drm | cut -d\' \' -f1)" = "$(uname -r)" && '
                        'test "$(readlink /usr/lib/libEGL_nvidia.so.0)" = "libEGL_nvidia.so.$driver" && '
                        'grep -Fx "blacklist nouveau" /usr/lib/modprobe.d/silen-nvidia.conf && '
                        'test -s /usr/share/glvnd/egl_vendor.d/10_nvidia.json && '
                        'test -x /usr/bin/nvidia-modprobe && '
                        'test ! -u /usr/bin/nvidia-modprobe && '
                        'systemctl is-active silen-nvidia-devices && '
                        'test ! -e /sys/module/nvidia && test ! -e /dev/nvidiactl && '
                        'test -s /usr/lib/firmware/nvidia/$driver/gsp_tu10x.bin && '
                        'test -s /usr/lib/gbm/nvidia-drm_gbm.so && '
                        'test -x /usr/libexec/silen-nvidia-devices && '
                        'grep -Fx "options nvidia-drm modeset=1 fbdev=1" /usr/lib/modprobe.d/silen-nvidia-drm.conf && '
                        'modprobe --show-depends nvidia_drm | grep -F /updates/nvidia/nvidia-modeset.ko && '
                        'printf "NVIDIA %s modules and userspace on Linux %s\\n" "$driver" "$(uname -r)" && '
                        'printf "SILEN_PROFILE_%s\\n" OK'
                    ).encode()
                )
            expect(b"SILEN_PROFILE_OK", timeout=30)
            send(
                f'test "$(cat /usr/share/silen/live-profile)" = "{args.profile}" && '.encode()
                + b'nm-online --quiet --timeout=30 && systemctl is-active NetworkManager && '
                b'! systemctl is-active --quiet systemd-networkd && '
                b'ip -4 address show scope global | grep -F "10.0.2.15/" && '
                b'modinfo rtw88_8822ce | grep -i c822 && test -s /usr/lib/firmware/rtw88/rtw8822c_fw.bin && '
                b'modinfo cfg80211 >/dev/null && modinfo mac80211 >/dev/null && '
                b'modinfo rtl8xxxu >/dev/null && modinfo rtw88_8822bu >/dev/null && '
                b'nmcli device status && nmcli device wifi list && '
                b'grep -Fx wifi.backend=wpa_supplicant /etc/NetworkManager/NetworkManager.conf && '
                b'sudo -n spk ls | grep -F linux-firmware-wifi && '
                b'test -s /usr/lib/firmware/regulatory.db.p7s && '
                b'printf "SILEN_NM_%s\\n" OK'
            )
            expect(b"SILEN_NM_OK", timeout=60)
            if args.desktop:
                wifi()
            else:
                send(
                    b'sudo -n systemctl start wpa_supplicant && busctl --system --no-pager status fi.w1.wpa_supplicant1 && '
                    b'printf "SILEN_WPA_%s\\n" OK'
                )
                expect(b"SILEN_WPA_OK", timeout=30)
            send(b'stty rows 24 cols 80 && TERM=linux sudo -n nmtui')
            expect("─".encode(), timeout=30)
            expect(b"Edit a connection", timeout=30)
            guest.stdin.write(b"\x1b")
            guest.stdin.flush()
            expect(b"$ ", timeout=30)
            send(b'TERM=linux nano -I /tmp/tui-test')
            expect(b"GNU nano", timeout=20)
            guest.stdin.write(b"\x18")
            guest.stdin.flush()
            expect(b"$ ", timeout=20)
            send(b'TERM=xterm-256color vim -Nu NONE -i NONE /tmp/tui-test')
            expect(b"[New", timeout=20)
            send(b":q!")
            expect(b"$ ", timeout=20)
            send(
                b'for attempt in {1..15}; do '
                b'if getent ahostsv4 kernel.org; then printf "SILEN_DNS_%s\\n" OK; break; fi; '
                b'sleep 1; done'
            )
            expect(b"SILEN_DNS_OK", timeout=60)
            if args.public_repo:
                public_repository()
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
                    if args.public_repo:
                        check("sudo -n mv /var/cache/spk /var/cache/spk-public && "
                              "sudo -n mv /etc/spk/repository.toml /etc/spk/public.toml", "SAVE_REPO")
                    command = (
                        f"echo {base64.b64encode(cert).decode()} | base64 -d > /tmp/repo-cert.pem && "
                        f"echo {base64.b64encode(config).decode()} | base64 -d > /tmp/repository.toml && "
                        "sudo -n install -m644 /tmp/repository.toml /etc/spk/repository.toml && "
                        "sudo -n env SSL_CERT_FILE=/tmp/repo-cert.pem spk sync && "
                        "spk ls -a && spk search hello && spk info hello && "
                        "sudo -n env SSL_CERT_FILE=/tmp/repo-cert.pem spk get live-probe && "
                        "hello && live-probe && sudo -n spk ls && "
                        "! sudo -n spk rm hello && sudo -n spk rm live-probe && sudo -n spk rm hello && "
                        'test ! -e /usr/bin/hello && printf "SILEN_PACKAGE_%s\\n" OK'
                    )
                    send(command.encode())
                    expect(b"SILEN_PACKAGE_OK", timeout=60)
                    if args.public_repo:
                        check("sudo -n mv /var/cache/spk /var/cache/spk-fixture && "
                              "sudo -n mv /var/cache/spk-public /var/cache/spk && "
                              "sudo -n mv /etc/spk/public.toml /etc/spk/repository.toml && "
                              "spk info neovim", "RESTORE_REPO")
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
            if args.audio_probe:
                send((
                    f'curl -fsS http://10.0.2.2:{download.server_port}/tone -o /tmp/audio-probe && '
                    'chmod 755 /tmp/audio-probe && timeout --preserve-status 5 /tmp/audio-probe && '
                    'printf "SILEN_AUDIO_%s\\n" OK'
                ).encode())
                expect(b"SILEN_AUDIO_OK", timeout=30)
            if args.desktop:
                desktop()
            send(b"sudo -n reboot")
            login()
            if args.desktop:
                auto_login()
            send(b"sudo -n poweroff")
            shutdown_output, _ = guest.communicate(timeout=90)
            log.write(shutdown_output)
            if guest.returncode:
                raise RuntimeError(f"QEMU exited with {guest.returncode}. See {log.name}.")
        finally:
            if guest.poll() is None:
                guest.kill()

if args.audio_probe:
    with wave.open(str(capture)) as playback:
        samples = playback.readframes(playback.getnframes())
        if sum(value != 0 for value in samples) < 4096:
            raise RuntimeError(f"No sustained audio in {capture}")
print("The live ISO passed the UEFI, login, D-Bus, logind, virtual terminal, overlay, tools, SPK, NetworkManager, DNS, reboot and poweroff checks.")
if args.graphics or args.desktop:
    print("The live ISO also detected the virtual DRM and HDA devices with matching kernel modules.")
if args.desktop:
    print("Two simulated radios scanned and connected using WPA-PSK through NetworkManager.")
    print("COSMIC started its panel and Wayland session. A virtual ALSA playback device was available through PipeWire.")
    print("The COSMIC terminal accepted a command typed through the virtual keyboard.")
    print("COSMIC logged out through its session service.")
if args.public_repo:
    print("The official signed index and six package-name installs passed.")
if args.x11_probe:
    print("The XWayland test program mapped a window inside COSMIC.")
if args.signed_repo:
    print("The live ISO also passed the signed HTTPS repository, DHCP, dependency installation and removal checks.")
elif args.hello_package:
    print("The live ISO also passed the DHCP, ping, HTTPS and local GNU Hello package checks.")
