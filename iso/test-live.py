#!/usr/bin/env python3
import argparse
import os
from pathlib import Path
import selectors
import shutil
import subprocess
import tempfile
import time

parser = argparse.ArgumentParser(description="Boot and test the normal Silen live ISO")
parser.add_argument("ovmf_code", type=Path)
parser.add_argument("ovmf_vars", type=Path)
args = parser.parse_args()
out = Path(__file__).resolve().parents[1] / "out"
image = out / "iso" / "silen-linux-x86_64.iso"
subprocess.run(
    ["sha256sum", "-c", image.name + ".sha256"], cwd=image.parent, check=True
)

with tempfile.TemporaryDirectory(prefix="live-test-", dir=out / "work") as tmp:
    vars_file = shutil.copyfile(args.ovmf_vars, Path(tmp) / "vars.fd")
    with (
        (out / "logs" / "live-serial.log").open("wb") as log,
        subprocess.Popen(
            [
                "qemu-system-x86_64", "-machine", "q35", "-m", "2048",
                "-smp", "2", "-display", "none", "-serial", "stdio",
                "-monitor", "none", "-drive",
                f"if=pflash,format=raw,readonly=on,file={args.ovmf_code.resolve()}",
                "-drive", f"if=pflash,format=raw,file={vars_file}",
                "-cdrom", str(image), "-boot", "d", "-nic",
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
                b'for attempt in {1..15}; do '
                b'if getent ahostsv4 kernel.org; then printf "SILEN_DNS_%s\\n" OK; break; fi; '
                b'sleep 1; done'
            )
            expect(b"SILEN_DNS_OK", timeout=60)
            send(b"sudo -n reboot")
            login()
            send(b"sudo -n poweroff")
            guest.wait(timeout=90)
            if guest.returncode:
                raise RuntimeError(f"QEMU exited with {guest.returncode}. See {log.name}.")
        finally:
            if guest.poll() is None:
                guest.kill()

print("The live ISO passed the UEFI, login, writable root, SPK, reboot and poweroff checks.")
