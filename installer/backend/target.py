"""Read-only inventory. Whole-disk eligibility is rechecked under privilege."""
import json
import re
import subprocess
from pathlib import Path

MIN_SIZE = 16 * 1024**3


def eligible(row, siblings):
    if not {"name","type","serial","size","ro","rm","mountpoints","fstype","pttype"}.issubset(row):
        return False
    name = row["name"]
    serial = str(row.get("serial") or "").strip()
    return (row["type"] == "disk" and re.fullmatch(r"(?:vd[a-z]+|sd[a-z]+|nvme[0-9]+n[0-9]+)", name)
            and row.get("ro") is False and row.get("rm") is False and int(row["size"]) >= MIN_SIZE
            and not row.get("children") and not any(row.get("mountpoints") or [])
            and not any(row.get(k) for k in ("fstype", "pttype"))
            and re.fullmatch(r"[A-Za-z0-9_.-]{1,100}", serial)
            and sum(str(r.get("serial") or "").strip() == serial for r in siblings) == 1)


def inventory():
    result = subprocess.check_output(["lsblk", "--json", "--bytes", "--output",
        "NAME,TYPE,VENDOR,MODEL,SERIAL,SIZE,RO,RM,FSTYPE,PTTYPE,MOUNTPOINTS"])
    rows = json.loads(result)["blockdevices"]
    return [dict(name=r["name"], type=r["type"], serial=str(r.get("serial") or "").strip(),
                 label=" ".join(str(r.get(k) or "").strip() for k in ("vendor","model","name","serial"))
                       + f"  ·  {int(r['size']) / 1024**3:.1f} GiB",
                 available=bool(eligible(r, rows)) and not any(Path("/sys/class/block", r["name"], "holders").iterdir()))
            for r in rows if r["type"] in ("disk","rom")]


if __name__ == "__main__":
    print(json.dumps(inventory()))
