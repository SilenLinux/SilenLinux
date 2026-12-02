"""Read-only inventory. Whole-disk eligibility is rechecked under privilege."""
import json
import re
import subprocess
from pathlib import Path

MIN_SIZE = 16 * 1024**3
SERIAL = re.compile(r"[A-Za-z0-9_.-]{1,100}")
DEVICE = re.compile(r"(?:vd[a-z]+|sd[a-z]+|nvme[0-9]+n[0-9]+)")
STACKED_FORMATS = {"linux_raid_member", "isw_raid_member", "ddf_raid_member",
                   "LVM2_member", "mpath_member", "zfs_member", "btrfs"}


def read_rows():
    result = subprocess.check_output(["lsblk", "--json", "--bytes", "--output",
        "NAME,TYPE,VENDOR,MODEL,SERIAL,SIZE,RO,RM,FSTYPE,PTTYPE,MOUNTPOINTS,MAJ:MIN"])
    return json.loads(result)["blockdevices"]


def live_disks(rows):
    try:
        device_number = subprocess.check_output(
            ["findmnt", "-n", "-o", "MAJ:MIN", "--mountpoint", "/run/initramfs/live"],
            text=True, stderr=subprocess.DEVNULL).strip()
    except (OSError, subprocess.CalledProcessError):
        return set()
    if not re.fullmatch(r"[1-9][0-9]*:[0-9]+", device_number):
        return set()

    def contains(row):
        return row.get("maj:min") == device_number or any(
            contains(child) for child in row.get("children") or [])

    return {row["name"] for row in rows
            if row.get("type") in ("disk", "rom") and contains(row)}


def has_mounts(row):
    if any(row.get("mountpoints") or []):
        return True
    return any(has_mounts(child) for child in row.get("children") or [])


def has_holders(row):
    try:
        return any(Path("/sys/class/block", str(row.get("name")), "holders").iterdir())
    except OSError:
        return True


def in_use(row):
    filesystem = row.get("fstype") or ""
    return (filesystem in STACKED_FORMATS or filesystem.endswith("_raid_member")
            or has_holders(row)
            or any(in_use(child) for child in row.get("children") or []))


def unavailable_reason(row, siblings, live, holders=False):
    name = str(row.get("name") or "")
    serial = str(row.get("serial") or "").strip()
    if name in live:
        return "Live installation medium"
    if row.get("type") == "rom":
        return "Optical media"
    if row.get("type") != "disk":
        return "Not a whole disk"
    if not live:
        return "Live installation medium could not be identified"
    if row.get("ro") is not False:
        return "Read-only"
    if row.get("rm") is not False:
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
        return "In use or part of a storage pool"
    return ""


def disk_sequence(name):
    try:
        sequence = Path("/sys/class/block", name, "diskseq").read_text().strip()
    except OSError:
        return ""
    return sequence if re.fullmatch(r"[1-9][0-9]*", sequence) else ""


def inventory():
    rows = read_rows()
    live = live_disks(rows)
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
        sequence = disk_sequence(name) if row.get("type") == "disk" else ""
        reason = unavailable_reason(row, rows, live, in_use(row))
        if not reason and not sequence:
            reason = "Disk identity could not be confirmed"
        parts = ["/dev/" + name]
        hardware = " ".join(part for part in (vendor, model) if part)
        if hardware:
            parts.append(hardware)
        parts.append(f"{size / 1024**3:.1f} GiB")
        result.append(dict(
            name=name, type=row.get("type"), path="/dev/" + name,
            vendor=vendor, model=model, serial=serial, diskseq=sequence,
            size=size, capacity=f"{size / 1024**3:.1f} GiB",
            removable=bool(row.get("rm")), live=name in live,
            label="  ·  ".join(parts),
            available=not reason, reason=reason))
    return result


if __name__ == "__main__":
    print(json.dumps(inventory()))
