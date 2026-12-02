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
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request
import zoneinfo
from pykickstart.parser import KickstartParser
from pykickstart.version import makeVersion

sys.path.insert(0, "/usr/libexec/silen")
from target import inventory, live_disk_name

DATA = Path("/usr/share/silen/install")
REPO = "https://dl.fedoraproject.org/pub/fedora/linux/releases/45/Everything/x86_64/os/"
KEY = "/usr/share/pki/rpm-gpg/RPM-GPG-KEY-fedora-45-primary"
USER_AGENT = "Silen-Installer/0.1"
LOG_PATH = Path("/var/log/silen-install.log")
LOG_DIR = Path("/var/log/silen-install")
FIELDS = ("user", "host", "full", "serial", "password",
          "lang", "layout", "zone")
LANGUAGE_LOCALES = {"en": "en_US.UTF-8", "de": "de_DE.UTF-8",
                    "fr": "fr_FR.UTF-8"}
LOCAL_PACKAGES = ("instantwm", "instantmenu", "instantcli",
                  "silen-symbols-fonts")
ANACONDA_LOGS = ("anaconda.log", "storage.log", "packaging.log",
                 "program.log", "dnf.log", "yum.log")
PROGRESS_PREFIX = "@@SILEN_PROGRESS@@"
ANACONDA_PROGRESS = re.compile(r"Installing\s+\S+\s+\((\d+)/(\d+)\)")
_progress_percent = -1
SITECUSTOMIZE = """\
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
# Anaconda forces BOOT_ISO unless --liveinst is used, but --liveinst ignores
# an explicit kickstart. Mark the configuration as a live OS after its CLI
# options are applied so the exit handler returns to the live desktop instead
# of rebooting the machine.
try:
    from pyanaconda.core.configuration.anaconda import AnacondaConfiguration
    _silen_set_from_opts = AnacondaConfiguration.set_from_opts
    def _silen_live_set_from_opts(self, opts):
        _silen_set_from_opts(self, opts)
        self.system._set_option("type", "LIVE_OS")
    AnacondaConfiguration.set_from_opts = _silen_live_set_from_opts
except Exception:
    pass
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


def progress(stage, percent, detail=""):
    global _progress_percent
    percent = max(0, min(100, int(percent)))
    if percent < _progress_percent:
        return
    _progress_percent = percent
    log(PROGRESS_PREFIX + " " + json.dumps(
        {"stage": stage, "percent": percent, "detail": detail},
        ensure_ascii=False, separators=(",", ":")))


def preserve_anaconda_logs():
    try:
        LOG_DIR.mkdir(mode=0o755, exist_ok=True)
        LOG_DIR.chmod(0o755)
    except OSError:
        return
    saved = False
    for name in ANACONDA_LOGS:
        source = Path("/tmp")/name
        if not source.is_file():
            continue
        try:
            shutil.copyfile(source, LOG_DIR/name)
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
    require(1 <= len(data["password"]) <= 4096
            and not any(ord(c)<32 or ord(c)==127 for c in data["password"]), "Password invalid")


def check_disk(serial):
    require(Path("/sys/firmware/efi").is_dir() and "rd.live.image" in Path("/proc/cmdline").read_text().split(), "Requires the UEFI live system")
    rows = inventory()
    candidates = [r for r in rows if r["available"] and r["serial"] == serial]
    require(len(candidates)==1, "Disk absent, unsafe or ambiguous")
    require(not candidates[0].get("live") and candidates[0]["name"] != live_disk_name(), "Live medium cannot be the installation target")
    dev = candidates[0]["name"]
    fd = os.open("/dev/"+dev, os.O_RDONLY | os.O_EXCL | os.O_NOFOLLOW)
    os.close(fd)
    return dev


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
%post --nochroot --erroronfail
cp -a --remove-destination /usr/share/silen/install/root/. /mnt/sysroot/
%end
%post --erroronfail
printf '\n[keyboard]\nlayouts = [{{ name = "{d['layout']}" }}]\n' >> /etc/skel/.config/instantwm/config.toml
usermod --comment "{d['full']}" {d['user']}
cp -a /etc/skel/. /home/{d['user']}/
chown -R {d['user']}:{d['user']} /home/{d['user']}
printf 'LANG={d['lang']}\nLANGUAGE={d.get('language', 'en')}\n' > /etc/locale.conf
chown root:root /etc/locale.conf
chmod 0644 /etc/locale.conf
restorecon -F /etc/locale.conf
systemctl set-default graphical.target
plymouth-set-default-theme silen
dracut --regenerate-all --force
/usr/libexec/silen/silen-finalize
restorecon -RF /home/{d['user']} /etc /usr/share/silen /usr/libexec/silen /usr/lib/systemd/system
test -s /boot/efi/EFI/fedora/grubx64.efi
test -s /boot/efi/EFI/fedora/shimx64.efi
test -s /boot/efi/EFI/silen/grubx64.efi
test -s /boot/efi/EFI/silen/shimx64.efi
test -s /boot/grub2/grub.cfg
test -n "$(ls /boot/loader/entries/*.conf)"
test -n "$(ls /boot/initramfs-*.img)"
test -s /etc/fstab
test -s /etc/locale.conf
test "$(stat -c '%a %U:%G' /etc/locale.conf)" = "644 root:root"
test -L /etc/resolv.conf
test -L /etc/systemd/system/multi-user.target.wants/silen-boot-sync.service
touch /var/lib/silen-install-verified
%end
%post --nochroot --erroronfail
test -f /mnt/sysroot/var/lib/silen-install-verified && touch {work}/verified
%end
"""


def anaconda_command(ks):
    compat = ks.parent / "compat"
    compat.mkdir(exist_ok=True)
    (compat / "sitecustomize.py").write_text(SITECUSTOMIZE)
    command = ["anaconda", "--profile", "fedora", "--text",
               "--noninteractive", "--nosave", "all", "--kickstart", str(ks)]
    env = os.environ.copy()
    for name in ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY", "QT_QPA_PLATFORM"):
        env.pop(name, None)
    env["PYTHONPATH"] = str(compat) + (":" + env["PYTHONPATH"] if env.get("PYTHONPATH") else "")
    uid = env.get("PKEXEC_UID", "")
    bus = Path(f"/run/user/{uid}/bus")
    if uid.isdigit() and bus.is_socket():
        env["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={bus}"
        env.setdefault("XDG_RUNTIME_DIR", str(bus.parent))
        return command, env
    return ["dbus-run-session", "--", *command], env


def run_logged(command, env):
    process = subprocess.Popen(command, env=env, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True,
                               errors="replace", bufsize=1)
    if process.stdout is None:
        raise ValueError("Could not capture the installation output")
    for line in process.stdout:
        match = ANACONDA_PROGRESS.search(line)
        if match:
            done, total = (int(value) for value in match.groups())
            if total > 0:
                progress("Installing packages",
                         40 + int(52 * done / total),
                         f"{done}/{total} packages")
        elif "Running post-installation scripts" in line:
            progress("Configuring the installed system", 93)
        log(line)
    if process.wait():
        raise subprocess.CalledProcessError(process.returncode, command)


def run(d, work, repo):
    progress("Validating installation settings", 1)
    validate(d)
    progress("Checking the installation disk", 3)
    disk=check_disk(d["serial"])
    items=[line.split() for line in (DATA/"target.sha256").read_text().splitlines()
           if line.strip()]
    progress("Downloading packages", 5)
    log("Downloading signed Fedora packages")
    paths=[]
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        futures=[pool.submit(fetch,item,repo) for item in items]
        for future in concurrent.futures.as_completed(futures):
            paths.append(future.result())
            log(f"Downloaded {len(paths)}/{len(items)} packages")
            progress("Downloading packages",
                     5 + int(22 * len(paths) / max(1, len(items))),
                     f"{len(paths)}/{len(items)} packages")
    progress("Verifying package signatures", 29)
    db=work/"keys"
    db.mkdir()
    subprocess.run(["rpmkeys","--dbpath",db,"--import",KEY],check=True)
    subprocess.run(["rpmkeys","--dbpath",db,"--define","_pkgverify_level signature","--checksig",*paths],check=True)
    progress("Preparing the local package repository", 32)
    for p in (DATA/"rpms").glob("*.rpm"):
        (repo/p.name).symlink_to(p)
    subprocess.run(["createrepo_c",repo],check=True)
    packages = selected_packages(d.get("language", ""))
    progress("Checking package availability", 35)
    package_preflight(repo, work, packages)
    password=subprocess.check_output(["openssl","passwd","-6","-stdin"],input=d.pop("password")+"\n",text=True).strip()
    ks=work/"install.ks"
    ks.write_text(kickstart(d, disk, repo, work, password))
    ks.chmod(0o600)
    KickstartParser(makeVersion()).readKickstart(str(ks))
    require(check_disk(d["serial"])==disk, "Target changed during download")
    progress("Installing Silen Linux", 38)
    log("Installing Silen Linux with Anaconda")
    command, env = anaconda_command(ks)
    try:
        run_logged(command, env)
    finally:
        preserve_anaconda_logs()
    progress("Verifying the installed system", 98)
    require((work/"verified").exists(),"Installed system could not be verified")
    log("Installation verified successfully")
    progress("Installation complete", 100)


if __name__=="__main__":
    try:
        require(os.geteuid()==0 and len(sys.argv)==1 and os.environ.get("PKEXEC_UID"),"Authentication required")
        os.umask(0o077)
        try:
            LOG_PATH.write_text(
                "Silen Linux installation log\n"
                f"Started: {time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}\n",
                encoding="utf-8")
            LOG_PATH.chmod(0o644)
        except OSError:
            pass
        with open("/run/silen-install.lock","w") as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            with tempfile.TemporaryDirectory(prefix="silen-install-",dir="/run") as work:
                with tempfile.TemporaryDirectory(prefix="silen-packages-", dir="/tmp") as repo:
                    log("Starting Silen Linux installation")
                    run(json.loads(sys.stdin.buffer.readline(16384)), Path(work), Path(repo))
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
