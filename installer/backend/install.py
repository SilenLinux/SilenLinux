#!/usr/bin/python3 -I
"""Fixed-action polkit helper for validated live installations."""
import concurrent.futures
import fcntl
import hashlib
import json
import os
import pwd
from pathlib import Path
import re
import selectors
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import urllib.request
import zoneinfo
from pykickstart.parser import KickstartParser
from pykickstart.version import makeVersion

sys.path.insert(0, "/usr/libexec/silen")
from account import hash_password, password_bytes
from target import DEVICE, disk_sequence, inventory

DATA = Path("/usr/share/silen/install")
REPO = "https://dl.fedoraproject.org/pub/fedora/linux/releases/45/Everything/x86_64/os/"
KEY = "/usr/share/pki/rpm-gpg/RPM-GPG-KEY-fedora-45-primary"
USER_AGENT = "Silen-Installer/0.1"
LOG_PATH = Path("/var/log/silen-install.log")
LOG_DIR = Path("/var/log/silen-install")
FIELDS = ("user", "host", "full", "serial", "disk", "diskseq", "password",
          "lang", "layout", "zone")
LANGUAGE_LOCALES = {"en": "en_US.UTF-8", "de": "de_DE.UTF-8",
                    "fr": "fr_FR.UTF-8"}
LOCAL_PACKAGES = ("instantwm", "instantmenu", "instantcli", "nocturne-launcher",
                  "silen-symbols-fonts")
ANACONDA_LOGS = ("anaconda.log", "storage.log", "packaging.log",
                 "program.log", "dnf.log", "yum.log")
PROGRESS_PREFIX = "@@SILEN_PROGRESS@@"
ANACONDA_PROGRESS = re.compile(r"Installing\s+\S+\s+\((\d+)/(\d+)\)")
ANACONDA_STAGES = {
    "Setting up the installation environment": "Setting up the installation environment",
    "Configuring storage": "Configuring storage",
    "Installing the software": "Preparing to install packages",
    "Installing boot loader": "Installing the boot loader",
    "Performing post-installation setup tasks": "Running post-installation setup",
    "Importing certificates": "Importing certificates",
    "Configuring installed system": "Configuring the installed system",
    "Writing network configuration": "Writing network configuration",
    "Creating users": "Creating the administrator account",
    "Generating initramfs": "Generating initramfs",
    "Running post-installation scripts": "Applying Silen system settings",
    "Finalizing installation": "Finalizing the installed system",
}
SITECUSTOMIZE = """\
import sys

if sys.orig_argv[-2:] == ["-m", "pyanaconda.modules.users"]:
    try:
        from account import fix_anaconda_account_labels
        fix_anaconda_account_labels()
    except Exception:
        raise SystemExit("Could not initialize the Silen Anaconda account handler")

try:
    import gi
    gi.require_version("BlockDev", "3.0")
    from gi.repository import BlockDev as blockdev
    _missing_lvm = blockdev.get_plugin_soname(blockdev.Plugin.LVM) is None
except Exception:
    _missing_lvm = False
if _missing_lvm:
    try:
        from blivet.devicelibs import lvm
    except Exception:
        pass
    else:
        _refresh = lvm.lvm_dbusd_refresh
        def _safe_refresh():
            try:
                _refresh()
            except TypeError:
                pass
        lvm.lvm_dbusd_refresh = _safe_refresh
"""
ANACONDA_ENTRY = """\
import runpy
import sys
from pyanaconda.core.configuration.anaconda import AnacondaConfiguration, conf

# Keep the explicit Kickstart and RPM payload. --liveinst would bypass both.
set_from_opts = AnacondaConfiguration.set_from_opts
type(conf.system).can_reboot = property(lambda self: False)

def set_live_options(self, opts):
    set_from_opts(self, opts)
    self.system._set_option("type", "LIVE_OS")
    if not self.system._is_live_os or self.system.can_reboot:
        raise RuntimeError("Could not prevent Anaconda from rebooting")

AnacondaConfiguration.set_from_opts = set_live_options
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")
"""


def require(condition, message):
    if not condition:
        raise ValueError(message)


def log(message):
    message = str(message)
    if not message.endswith("\n"):
        message += "\n"
    sys.stdout.write(message)
    sys.stdout.flush()
    try:
        with LOG_PATH.open("a", encoding="utf-8", errors="replace") as stream:
            stream.write(message)
    except OSError:
        pass


def selected_packages(language=""):
    packages = []
    for line in (DATA/"packages.conf").read_text(encoding="utf-8").splitlines():
        package = line.strip()
        if package and not package.startswith("#"):
            packages.append(package)
    if language in LANGUAGE_LOCALES:
        packages.append("glibc-langpack-" + language)
    packages.extend(LOCAL_PACKAGES)
    return list(dict.fromkeys(packages))


def progress(stage, completed=None, total=None):
    log(PROGRESS_PREFIX + " " + json.dumps(
        {"stage": stage, "completed": completed, "total": total},
        ensure_ascii=False, separators=(",", ":")))


def preserve_anaconda_logs(password_hash):
    encoded_hash = password_hash.encode("ascii")
    try:
        LOG_DIR.mkdir(mode=0o755, exist_ok=True)
        LOG_DIR.chmod(0o755)
    except OSError:
        return
    saved = False
    for name in ANACONDA_LOGS:
        source = Path("/tmp")/name
        try:
            fd = os.open(source, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
            with os.fdopen(fd, "rb") as stream:
                info = os.fstat(stream.fileno())
                if info.st_uid != 0 or not stat.S_ISREG(info.st_mode):
                    continue
                with (LOG_DIR/name).open("wb") as destination:
                    for line in stream:
                        destination.write(line.replace(encoded_hash, b"[redacted]"))
            (LOG_DIR/name).chmod(0o644)
            saved = True
        except OSError:
            pass
    if saved:
        log(f"Anaconda diagnostic logs saved in {LOG_DIR}")


def package_repository(repo, work):
    repo_file = work/"silen-local.repo"
    repo_file.write_text(
        "[silen-local]\n"
        "name=Silen Linux local installation repository\n"
        f"baseurl={repo.as_uri()}\n"
        "enabled=1\n"
        "gpgcheck=0\n",
        encoding="utf-8")
    return repo_file


def package_preflight(repo, work, packages):
    log("Checking package availability before touching the target disk")
    repo_file = package_repository(repo, work)
    try:
        import libdnf5
    except ImportError:
        missing = []
        cache = work/"preflight-cache"
        cache.mkdir()
        command = ["dnf5", "--repofrompath",
                   f"silen-local,{repo.as_uri()}", "--repo=silen-local",
                   f"--setopt=cachedir={cache}", "--setopt=install_weak_deps=False",
                   "repoquery", "--available", "--queryformat", "%{name}\n",
                   *packages]
        result = subprocess.run(command, text=True, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE)
        available = {line.strip() for line in result.stdout.splitlines()
                     if line.strip()}
        missing = [package for package in packages
                   if package not in available]
        if missing:
            raise ValueError(
                "Package availability preflight failed; missing: "
                + ", ".join(missing))
        require(result.returncode == 0,
                "Package availability preflight could not query the repository")
        return
    root = work/"preflight-root"
    cache = work/"preflight-cache"
    root.mkdir()
    cache.mkdir()
    try:
        base = libdnf5.base.Base()
        config = base.get_config()
        config.installroot = str(root)
        config.cachedir = str(cache)
        config.install_weak_deps = False
        base.get_vars().set("releasever", "45")
        base.setup()
        sack = base.get_repo_sack()
        sack.create_repos_from_file(str(repo_file))
        sack.load_repos(libdnf5.repo.Repo.Type_AVAILABLE)
        goal = libdnf5.base.Goal(base)
        for package in packages:
            goal.add_install(package)
        transaction = goal.resolve()
    except Exception as error:
        raise ValueError("Package availability preflight failed: "
                         + str(error)) from error
    if transaction.get_problems():
        details = transaction.get_resolve_logs_as_strings()
        detail = "; ".join(details) if details else "unresolved dependencies"
        raise ValueError("Package availability preflight failed: " + detail)
    log(f"Package availability preflight passed for {len(packages)} packages")


def validate(data):
    require(isinstance(data, dict), "Invalid installation request")
    for field in FIELDS:
        require(isinstance(data.get(field), str), "Missing or invalid " + field)
    for field, pattern in {"user":r"[a-z][a-z0-9_]{0,30}", "host":r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?",
                           "full":r"[\w .'-]{1,64}", "serial":r"[A-Za-z0-9_.-]{1,100}"}.items():
        require(re.fullmatch(pattern, data[field]), "Invalid " + field)
    require(data["full"].strip(), "Full name is empty")
    require(DEVICE.fullmatch(data["disk"]) and
            re.fullmatch(r"[1-9][0-9]{0,19}", data["diskseq"]),
            "Invalid disk identity")
    require(data["user"] not in {u.pw_name for u in pwd.getpwall()}, "Reserved username")
    language = data.get("language")
    if language is None:
        language = next((code for code, locale in LANGUAGE_LOCALES.items()
                         if locale == data["lang"]), None)
    require(isinstance(language, str) and language in LANGUAGE_LOCALES,
            "Invalid language")
    data["language"] = language
    require(data["lang"] in LANGUAGE_LOCALES.values() and
            data["layout"] in ("us","de","fr") and
            data["zone"] in zoneinfo.available_timezones(),
            "Invalid localization")
    require(re.fullmatch(r"[A-Za-z0-9_+./-]+", data["zone"]) and
            (Path("/usr/share/zoneinfo") / data["zone"]).is_file() and ".." not in data["zone"] and not data["zone"].startswith("/"), "Invalid time zone")
    password_bytes(data["password"])


def check_disk(serial, disk, sequence):
    firmware = Path("/sys/firmware/efi")
    require(firmware.is_dir() and "rd.live.image" in Path("/proc/cmdline").read_text().split(),
            "Requires the UEFI live system")
    require((firmware / "fw_platform_size").read_text().strip() == "64",
            "Requires 64-bit UEFI firmware")
    rows = inventory()
    require(any(r["available"] and not r["live"] and r["serial"] == serial
                and r["name"] == disk and r["diskseq"] == sequence for r in rows),
            "Selected disk changed, is in use, or could not be verified")
    fd = os.open("/dev/" + disk, os.O_RDONLY | os.O_EXCL | os.O_NOFOLLOW)
    try:
        require(disk_sequence(disk) == sequence, "Selected disk changed")
    finally:
        os.close(fd)


def fetch(item, cache):
    digest, filename = item
    url = REPO+"Packages/"+filename[0].lower()+"/"+filename
    path = cache/filename
    for attempt in range(3):
        h = hashlib.sha256()
        request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        try:
            with urllib.request.urlopen(request, timeout=90) as res, path.open("xb") as f:
                require(res.url.startswith("https://"), "Insecure mirror")
                while chunk := res.read(1024*1024):
                    h.update(chunk)
                    f.write(chunk)
            require(h.hexdigest()==digest,"RPM checksum mismatch")
            return path
        except (OSError, ValueError) as error:
            path.unlink(missing_ok=True)
            if attempt == 2:
                raise ValueError(f"Could not download {filename}: {error}") from error
            time.sleep(2 * (attempt + 1))


def kickstart(d, disk, repo, work, password):
    packages = "\n".join(selected_packages(d.get("language", "")))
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
clearpart --all --initlabel --disklabel=gpt --drives={disk}
part /boot/efi --fstype=efi --size=600 --ondisk={disk}
part /boot --fstype=ext4 --size=1024 --ondisk={disk}
part / --fstype=ext4 --size=8192 --grow --ondisk={disk}
bootloader --boot-drive={disk} --leavebootorder
selinux --enforcing
services --enabled=NetworkManager,sddm,bluetooth,systemd-resolved
firstboot --disable
%packages --nocore --exclude-weakdeps
{packages}
%end
%pre --erroronfail
test "$(cat /sys/class/block/{disk}/diskseq)" = "{d['diskseq']}"
%end
%post --nochroot --erroronfail
set -eu
for mountpoint in /mnt/sysroot /mnt/sysroot/boot /mnt/sysroot/boot/efi; do
    source=$(findmnt -rn -o SOURCE --mountpoint "$mountpoint")
    test "$(lsblk -dnro PKNAME "$source")" = "{disk}"
done
test "$(cat /sys/class/block/{disk}/diskseq)" = "{d['diskseq']}"
cp -a --no-preserve=ownership --remove-destination /usr/share/silen/install/root/. /mnt/sysroot/
%end
%post --erroronfail --interpreter=/bin/bash
set -eu
printf '\n[keyboard]\nlayouts = [{{ name = "{d['layout']}" }}]\n' >> /etc/skel/.config/instantwm/config.toml
usermod --comment "{d['full']}" {d['user']}
cp -a /etc/skel/. /home/{d['user']}/
chown -R {d['user']}:{d['user']} /home/{d['user']}
test "$(getent passwd {d['user']} | cut -d: -f6)" = "/home/{d['user']}"
test "$(stat -c '%U:%G' /home/{d['user']})" = "{d['user']}:{d['user']}"
id -nG {d['user']} | tr ' ' '\n' | grep -Fxq wheel
sudo -l -U {d['user']} -- /usr/bin/id >/dev/null
printf 'LANG={d['lang']}\nLANGUAGE={d.get('language', 'en')}\n' > /etc/locale.conf
chown root:root /etc/locale.conf
chmod 0644 /etc/locale.conf
restorecon -F /etc/locale.conf
systemctl set-default graphical.target
plymouth-set-default-theme silen
dracut --regenerate-all --force
/usr/libexec/silen/silen-finalize
# Copying the defaults directory also copies its /usr/share SELinux label
# onto the target root. Restore the root label without traversing mounts.
restorecon -F /
matchpathcon -V /
restorecon -RF /home/{d['user']} /etc /usr/share/silen /usr/libexec/silen /usr/lib/systemd/system
test -s /boot/efi/EFI/fedora/grubx64.efi
test -s /boot/efi/EFI/fedora/shimx64.efi
test -s /boot/efi/EFI/silen/grubx64.efi
test -s /boot/efi/EFI/silen/shimx64.efi
test -s /boot/grub2/grub.cfg
compgen -G '/boot/loader/entries/*.conf' >/dev/null
compgen -G '/boot/initramfs-*.img' >/dev/null
test -s /etc/fstab
cmp -s /etc/os-release /usr/share/silen/os-release
cmp -s /usr/lib/os-release /usr/share/silen/os-release
test -x /etc/kernel/install.d/19-silen-branding.install
test -s /etc/locale.conf
test "$(stat -c '%a %U:%G' /etc/locale.conf)" = "644 root:root"
locale -a | grep -Fxq '{d["lang"].removesuffix(".UTF-8")}.utf8'
test "$(readlink /etc/resolv.conf)" = ../run/systemd/resolve/stub-resolv.conf
for unit in NetworkManager.service systemd-resolved.service sddm.service silen-boot-sync.service silen-boot-sync.path; do
    systemctl is-enabled --quiet "$unit"
done
touch /var/lib/silen-install-verified
%end
%post --nochroot --erroronfail
set -eu
test -f /mnt/sysroot/var/lib/silen-install-verified
awk -F: 'NR == 1 {{ expected = $0; next }}
    $1 == "{d['user']}" {{ user_ok = ($2 == expected) }}
    $1 == "root" {{ root_locked = ($2 ~ /^[!*]/) }}
    END {{ exit !(user_ok && root_locked) }}' {work}/account.hash /mnt/sysroot/etc/shadow
touch {work}/verified
%end
"""


def anaconda_command(ks):
    compat = ks.parent / "compat"
    compat.mkdir(exist_ok=True)
    (compat / "sitecustomize.py").write_text(SITECUSTOMIZE)
    shutil.copyfile(Path(__file__).with_name("account.py"), compat / "account.py")
    entry = ks.parent / "silen-anaconda.py"
    entry.write_text(ANACONDA_ENTRY)
    command = ["/usr/bin/python3", str(entry), "/usr/bin/anaconda",
               "--profile", "fedora", "--text", "--noninteractive",
               "--noeject", "--nosave", "all", "--kickstart", str(ks)]
    env = os.environ.copy()
    for name in ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY", "QT_QPA_PLATFORM"):
        env.pop(name, None)
    env["PYTHONPATH"] = str(compat)
    env["LC_ALL"] = "C.UTF-8"
    env["GRUB_DISABLE_OS_PROBER"] = "true"
    uid = env.get("PKEXEC_UID", "")
    bus = Path(f"/run/user/{uid}/bus")
    if uid.isdigit() and bus.is_socket():
        env["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={bus}"
        env.setdefault("XDG_RUNTIME_DIR", str(bus.parent))
        return command, env
    return ["dbus-run-session", "--", *command], env


def anaconda_progress(line):
    line = line.strip()
    if match := ANACONDA_PROGRESS.fullmatch(line):
        completed, total = map(int, match.groups())
        if 0 < completed <= total:
            return "Installing packages", completed, total
    elif line in ANACONDA_STAGES:
        return (ANACONDA_STAGES[line],)
    return None


def run_logged(command, env, password_hash):
    account_failure = False

    def record(raw):
        nonlocal account_failure
        line = raw.decode("utf-8", errors="replace").replace(password_hash, "[redacted]")
        if event := anaconda_progress(line):
            progress(*event)
        if "Unable to set password for new user" in line:
            account_failure = True
        log(line)

    with subprocess.Popen(command, env=env, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT) as process, selectors.DefaultSelector() as selector:
        fd = process.stdout.fileno()
        os.set_blocking(fd, False)
        selector.register(fd, selectors.EVENT_READ)
        pending = bytearray()

        def consume(chunk):
            pending.extend(chunk)
            lines = pending.split(b"\n")
            pending[:] = lines.pop()
            for line in lines:
                record(line)

        while process.poll() is None:
            if selector.select(timeout=0.25):
                chunk = os.read(fd, 65536)
                if not chunk:
                    break
                consume(chunk)
        status = process.wait()
        # A surviving helper can inherit stdout. Drain queued output without
        # waiting for that helper to close its copy of the pipe.
        try:
            consume(os.read(fd, fcntl.fcntl(fd, fcntl.F_GETPIPE_SZ)))
        except BlockingIOError:
            pass
        if pending:
            record(pending)
    if account_failure:
        raise ValueError("Anaconda could not set the account password. See the installation log for details")
    if status:
        raise subprocess.CalledProcessError(status, command)


def run(d, work, repo):
    progress("Validating installation settings")
    validate(d)
    password_hash = hash_password(d.pop("password"))
    progress("Checking the installation disk")
    disk = d["disk"]
    check_disk(d["serial"], disk, d["diskseq"])
    items=[line.split() for line in (DATA/"target.sha256").read_text().splitlines()
           if line.strip()]
    progress("Downloading packages", 0, len(items))
    log("Downloading signed Fedora packages")
    paths=[]
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        futures=[pool.submit(fetch,item,repo) for item in items]
        for future in concurrent.futures.as_completed(futures):
            paths.append(future.result())
            log(f"Downloaded {len(paths)}/{len(items)} packages")
            progress("Downloading packages", len(paths), len(items))
    progress("Verifying package signatures")
    db=work/"keys"
    db.mkdir()
    subprocess.run(["rpmkeys","--dbpath",db,"--import",KEY],check=True)
    subprocess.run(["rpmkeys","--dbpath",db,"--define","_pkgverify_level signature","--checksig",*paths],check=True)
    progress("Preparing the local package repository")
    for p in (DATA/"rpms").glob("*.rpm"):
        (repo/p.name).symlink_to(p)
    subprocess.run(["createrepo_c",repo],check=True)
    packages = selected_packages(d.get("language", ""))
    progress("Checking package availability")
    package_preflight(repo, work, packages)
    with (work / "account.hash").open("x", encoding="ascii") as credential:
        credential.write(password_hash + "\n")
    ks = work / "install.ks"
    with ks.open("x", encoding="utf-8") as config:
        config.write(kickstart(d, disk, repo, work, password_hash))
    try:
        KickstartParser(makeVersion()).readKickstart(str(ks))
    except Exception:
        raise ValueError("Could not validate the generated installation configuration") from None
    check_disk(d["serial"], disk, d["diskseq"])
    progress("Starting Anaconda")
    log("Installing Silen Linux with Anaconda")
    command, env = anaconda_command(ks)
    try:
        run_logged(command, env, password_hash)
    finally:
        preserve_anaconda_logs(password_hash)
    progress("Verifying the installed system")
    require((work/"verified").exists(),"Installed system could not be verified")
    log("Installation verified successfully")


if __name__=="__main__":
    try:
        require(os.geteuid()==0 and len(sys.argv)==1 and os.environ.get("PKEXEC_UID"),"Authentication required")
        os.umask(0o077)
        with open("/run/silen-install.lock","w") as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            try:
                LOG_PATH.write_text(
                    "Silen Linux installation log\n"
                    f"Started: {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}\n",
                    encoding="utf-8")
                LOG_PATH.chmod(0o644)
            except OSError:
                pass
            with tempfile.TemporaryDirectory(prefix="silen-install-",dir="/run") as work:
                with tempfile.TemporaryDirectory(prefix="silen-packages-", dir="/tmp") as repo:
                    log("Starting Silen Linux installation")
                    try:
                        request = json.loads(sys.stdin.buffer.readline(32768))
                    except (UnicodeError, ValueError):
                        raise ValueError("Invalid installation request") from None
                    run(request, Path(work), Path(repo))
    except Exception as error:
        if isinstance(error, subprocess.CalledProcessError):
            detail = f"{Path(error.cmd[0]).name} exited with status {error.returncode}"
        elif isinstance(error, OSError):
            detail = (error.strerror or str(getattr(error, "reason", ""))
                      or str(error) or type(error).__name__)
        elif isinstance(error, ValueError):
            detail = str(error)
        else:
            detail = type(error).__name__
        log("Installation stopped: " + detail)
        log(f"Installation log: {LOG_PATH}")
        sys.exit(1)
