#!/usr/bin/python3 -I
"""Fixed-action polkit helper. The live image keeps physical installation gated until verified."""
import concurrent.futures
import fcntl
import hashlib
import json
import os
import pwd
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import urllib.request
import zoneinfo
from pykickstart.parser import KickstartParser
from pykickstart.version import makeVersion

sys.path.insert(0, "/usr/libexec/silen")
from target import inventory

DATA = Path("/usr/share/silen/install")
REPO = "https://dl.fedoraproject.org/pub/fedora/linux/releases/45/Everything/x86_64/os/"
KEY = "/usr/share/pki/rpm-gpg/RPM-GPG-KEY-fedora-45-primary"
USER_AGENT = "Silen-Installer/0.1"
FIELDS = ("user", "host", "full", "serial", "confirm", "password",
          "lang", "layout", "zone")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def validate(data):
    require(isinstance(data, dict), "Invalid installation request")
    for field in FIELDS:
        require(isinstance(data.get(field), str), "Missing or invalid " + field)
    for field, pattern in {"user":r"[a-z][a-z0-9_]{0,30}", "host":r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?",
                           "full":r"[\w .'-]{1,64}", "serial":r"[A-Za-z0-9_.-]{1,100}"}.items():
        require(re.fullmatch(pattern, data[field]), "Invalid " + field)
    require(data["full"].strip(), "Full name is empty")
    require(data["user"] not in {u.pw_name for u in pwd.getpwall()}, "Reserved username")
    require(data["lang"] in ("en_US.UTF-8","de_DE.UTF-8","fr_FR.UTF-8") and
            data["layout"] in ("us","de","fr") and data["zone"] in zoneinfo.available_timezones(), "Invalid localization")
    require(re.fullmatch(r"[A-Za-z0-9_+./-]+", data["zone"]) and
            (Path("/usr/share/zoneinfo") / data["zone"]).is_file() and ".." not in data["zone"] and not data["zone"].startswith("/"), "Invalid time zone")
    require(data["confirm"] == data["serial"] and 10 <= len(data["password"]) <= 128
            and not any(ord(c)<32 for c in data["password"]), "Confirmation or password invalid")


def check_disk(serial):
    require(Path("/sys/firmware/efi").is_dir() and "rd.live.image" in Path("/proc/cmdline").read_text().split(), "Requires the UEFI live system")
    rows = inventory()
    candidates = [r for r in rows if r["available"] and r["serial"] == serial]
    require(len(candidates)==1, "Disk absent, unsafe or ambiguous")
    # Validation builds permit writes only inside the dedicated QEMU fixture.
    require(Path("/sys/class/dmi/id/product_serial").read_text().strip()=="SilenInstallerTest"
            and serial=="SILEN_TEST_DISK", "Physical installation is disabled pending validation")
    require(subprocess.check_output(["systemd-detect-virt","--vm"],text=True).strip() in ("qemu","kvm"), "Requires the disposable validation VM")
    require(len([r for r in rows if r["type"] == "disk"])==1, "Unrelated storage attached")
    live = subprocess.check_output(["findmnt","-n","-o","SOURCE","--mountpoint","/run/initramfs/live"],text=True).strip()
    require(any(r["type"]=="rom" and live=="/dev/"+r["name"] for r in rows), "Live medium is not a verified optical source")
    dev = candidates[0]["name"]
    require(not subprocess.check_output(["wipefs","--noheadings","--output","TYPE","/dev/"+dev]).strip(), "Existing signatures")
    fd = os.open("/dev/"+dev, os.O_RDONLY | os.O_EXCL | os.O_NOFOLLOW)
    os.close(fd)
    return dev


def fetch(item, cache):
    digest, filename = item
    url = REPO+"Packages/"+filename[0].lower()+"/"+filename
    path = cache/filename
    h = hashlib.sha256()
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=90) as res, path.open("xb") as f:
        require(res.url.startswith("https://"), "Insecure mirror")
        while chunk := res.read(1024*1024):
            h.update(chunk)
            f.write(chunk)
    require(h.hexdigest()==digest,"RPM checksum mismatch")
    return path


def kickstart(d, disk, repo, work, password):
    packages=(DATA/"packages.conf").read_text()
    packages="\n".join(s for s in packages.splitlines() if s and not s.startswith("#"))
    # Only validated values enter Kickstart. Account comments are applied separately.
    return f"""text --non-interactive
url --url=file://{repo}
lang {d['lang']}
keyboard {d['layout']}
timezone {d['zone']} --utc
network --hostname={d['host']}
rootpw --lock
user --name={d['user']} --groups=wheel --iscrypted --password={password}
ignoredisk --only-use={disk}
clearpart --none --initlabel --disklabel=gpt --drives={disk}
part /boot/efi --fstype=efi --size=600 --ondisk={disk}
part /boot --fstype=ext4 --size=1024 --ondisk={disk}
part / --fstype=ext4 --size=8192 --grow --ondisk={disk}
bootloader --boot-drive={disk} --leavebootorder
selinux --enforcing
services --enabled=NetworkManager,sddm,bluetooth,systemd-resolved
firstboot --disable
%packages --nocore --exclude-weakdeps
{packages}
instantwm
instantmenu
instantcli
silen-symbols-fonts
%end
%post --nochroot --erroronfail
cp -a --remove-destination /usr/share/silen/install/root/. /mnt/sysroot/
%end
%post --erroronfail
printf '\n[keyboard]\nlayouts = [{{ name = "{d['layout']}" }}]\n' >> /etc/skel/.config/instantwm/config.toml
usermod --comment "{d['full']}" {d['user']}
cp -a /etc/skel/. /home/{d['user']}/
chown -R {d['user']}:{d['user']} /home/{d['user']}
systemctl set-default graphical.target
plymouth-set-default-theme silen
dracut --regenerate-all --force
restorecon -RF /home/{d['user']} /etc /usr/share/silen
test -s /boot/efi/EFI/fedora/grubx64.efi
test -s /boot/efi/EFI/fedora/shimx64.efi
test -s /boot/grub2/grub.cfg
test -n "$(ls /boot/loader/entries/*.conf)"
test -n "$(ls /boot/initramfs-*.img)"
test -s /etc/fstab
touch /var/lib/silen-install-verified
%end
%post --nochroot --erroronfail
test -f /mnt/sysroot/var/lib/silen-install-verified && touch {work}/verified
%end
"""


def run(d, work, repo):
    validate(d)
    disk=check_disk(d["serial"])
    items=[line.split() for line in (DATA/"target.sha256").read_text().splitlines()]
    print("Downloading signed Fedora packages",flush=True)
    paths=[]
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        futures=[pool.submit(fetch,item,repo) for item in items]
        for future in concurrent.futures.as_completed(futures):
            paths.append(future.result())
            print(f"Downloaded {len(paths)}/{len(items)} packages",flush=True)
    db=work/"keys"
    db.mkdir()
    subprocess.run(["rpmkeys","--dbpath",db,"--import",KEY],check=True)
    subprocess.run(["rpmkeys","--dbpath",db,"--define","_pkgverify_level signature","--checksig",*paths],check=True)
    for p in (DATA/"rpms").glob("*.rpm"):
        (repo/p.name).symlink_to(p)
    subprocess.run(["createrepo_c",repo],check=True)
    password=subprocess.check_output(["openssl","passwd","-6","-stdin"],input=d.pop("password")+"\n",text=True).strip()
    ks=work/"install.ks"
    ks.write_text(kickstart(d, disk, repo, work, password))
    ks.chmod(0o600)
    KickstartParser(makeVersion()).readKickstart(str(ks))
    require(check_disk(d["serial"])==disk, "Target changed during download")
    print("Installing Silen Linux with Anaconda",flush=True)
    subprocess.run(["anaconda","--profile","fedora","--liveinst","--text","--noninteractive","--nosave","all","--kickstart",ks],check=True)
    require((work/"verified").exists(),"Installed system could not be verified")


if __name__=="__main__":
    try:
        require(os.geteuid()==0 and len(sys.argv)==1 and os.environ.get("PKEXEC_UID"),"Authentication required")
        os.umask(0o077)
        with open("/run/silen-install.lock","w") as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            with tempfile.TemporaryDirectory(prefix="silen-install-",dir="/run") as work:
                with tempfile.TemporaryDirectory(prefix="silen-packages-", dir="/tmp") as repo:
                    run(json.loads(sys.stdin.buffer.readline(16384)), Path(work), Path(repo))
    except Exception as error:
        if isinstance(error, subprocess.CalledProcessError):
            detail = f"{Path(error.cmd[0]).name} exited with status {error.returncode}"
        elif isinstance(error, OSError):
            detail = error.strerror or str(getattr(error, "reason", "I/O failed"))
        elif isinstance(error, ValueError):
            detail = str(error)
        else:
            detail = type(error).__name__
        print("Installation stopped:", detail, flush=True)
        sys.exit(1)
