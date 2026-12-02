"""Read-only inventory. Whole-disk eligibility is rechecked under privilege."""
import json
import re
import subprocess
from pathlib import Path

MIN_SIZE = 16 * 1024**3
SERIAL = re.compile(r"[A-Za-z0-9_.-]{1,100}")
DEVICE = re.compile(r"(?:vd[a-z]+|sd[a-z]+|nvme[0-9]+n[0-9]+)")


def flatten(rows):
    for row in rows:
        yield row
        yield from flatten(row.get("children") or [])


def read_rows():
    result = subprocess.check_output(["lsblk", "--json", "--bytes", "--output",
        "NAME,TYPE,VENDOR,MODEL,SERIAL,SIZE,RO,RM,FSTYPE,PTTYPE,MOUNTPOINTS,PKNAME"])
    return json.loads(result)["blockdevices"]


def live_disk_name(rows=None):
    try:
        source = subprocess.check_output(
            ["findmnt", "-n", "-o", "SOURCE", "--mountpoint", "/run/initramfs/live"],
            text=True, stderr=subprocess.DEVNULL).strip()
    except (OSError, subprocess.CalledProcessError):
        return ""
    if not source.startswith("/dev/"):
        return ""
    name = Path(source).name
    if rows is None:
        rows = read_rows()
    for row in flatten(rows):
        if row.get("name") == name:
            return str(row.get("pkname") or row.get("name"))
    return name


def has_mounts(row):
    if any(row.get("mountpoints") or []):
        return True
    return any(has_mounts(child) for child in row.get("children") or [])


def has_holders(row):
    try:
        return any(Path("/sys/class/block", str(row.get("name")), "holders").iterdir())
    except OSError:
        return False


def in_use(row):
    return has_holders(row) or any(in_use(child) for child in row.get("children") or [])


def eligible(row, siblings, live=""):
    if not {"name","type","serial","size","ro","rm","mountpoints","fstype","pttype"}.issubset(row):
        return False
    name = str(row.get("name") or "")
    serial = str(row.get("serial") or "").strip()
    return (row.get("type") == "disk" and name != live
            and DEVICE.fullmatch(name)
            and row.get("ro") is False and row.get("rm") is False
            and int(row.get("size") or 0) >= MIN_SIZE
            and not has_mounts(row)
            and bool(SERIAL.fullmatch(serial))
            and sum(str(r.get("serial") or "").strip() == serial for r in siblings) == 1)


def unavailable_reason(row, siblings, live="", holders=False):
    name = str(row.get("name") or "")
    serial = str(row.get("serial") or "").strip()
    if name == live:
        return "Live installation medium"
    if row.get("type") == "rom":
        return "Optical media"
    if row.get("type") != "disk":
        return "Not a whole disk"
    if row.get("ro") is True:
        return "Read-only"
    if row.get("rm") is True:
        return "Removable media"
    if int(row.get("size") or 0) < MIN_SIZE:
        return "Smaller than 16 GiB"
    if not serial:
        return "Missing disk serial"
    if not SERIAL.fullmatch(serial):
        return "Unsupported disk serial"
    if sum(str(r.get("serial") or "").strip() == serial for r in siblings) != 1:
        return "Duplicate disk serial"
    if has_mounts(row):
        return "Mounted filesystem"
    if holders:
        return "In use by another device"
    return ""


def inventory():
    rows = read_rows()
    live = live_disk_name(rows)
    result = []
    for row in rows:
        if row.get("type") not in ("disk", "rom"):
            continue
        name = str(row.get("name") or "")
        if row.get("type") == "disk" and not DEVICE.fullmatch(name):
            continue
        serial = str(row.get("serial") or "").strip()
        vendor = str(row.get("vendor") or "").strip()
        model = str(row.get("model") or "").strip()
        size = int(row.get("size") or 0)
        holders = in_use(row)
        reason = unavailable_reason(row, rows, live, holders)
        parts = ["/dev/" + name]
        hardware = " ".join(part for part in (vendor, model) if part)
        if hardware:
            parts.append(hardware)
        parts.append(f"{size / 1024**3:.1f} GiB")
        result.append(dict(
            name=name, type=row.get("type"), path="/dev/" + name,
            vendor=vendor, model=model, serial=serial,
            size=size, capacity=f"{size / 1024**3:.1f} GiB",
            removable=bool(row.get("rm")), live=name == live,
            label="  ·  ".join(parts),
            available=not reason, reason=reason))
    return result


if __name__ == "__main__":
    print(json.dumps(inventory()))
