"""Pure tests for target identification and generated Anaconda inputs."""
import ctypes
import subprocess
import sys
import time
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
from target import inventory, live_disks, unavailable_reason
from account import hash_password, fix_anaconda_account_labels
from install import anaconda_command, anaconda_progress, validate, check_disk, kickstart, run_logged
from pykickstart.parser import KickstartParser
from pykickstart.version import makeVersion


class Safety(unittest.TestCase):
    def setUp(self):
        self.disk = dict(name="vda", type="disk", serial="EMPTY_DISK", size=22*1024**3, ro=False,
                         rm=False, mountpoints=[None], fstype=None, pttype=None, children=[])
        self.form = dict(user="observer", full="Silen Tester", host="observatory", serial="EMPTY_DISK",
                         disk="vda", diskseq="7", lang="en_US.UTF-8", layout="us", zone="UTC",
                         password="fixture-only-password")

    def test_unique_serial(self):
        self.assertEqual(unavailable_reason(self.disk, [self.disk], {"sr0"}), "")
        duplicate = dict(self.disk, name="vdb")
        self.assertEqual(unavailable_reason(self.disk, [self.disk, duplicate], {"sr0"}),
                         "Duplicate disk serial")

    def test_partitioned_disk_is_selectable(self):
        for name in ("vda", "sda", "nvme0n1"):
            disk = dict(self.disk, name=name, pttype="gpt",
                        children=[dict(name=name + "1", type="part", fstype="ext4", mountpoints=[None])])
            self.assertEqual(unavailable_reason(disk, [disk], {"sr0"}), "")

    def test_mounted_storage_is_rejected(self):
        for change in [dict(mountpoints=["/"]),
                       dict(children=[dict(name="vda1", type="part", mountpoints=["/boot"])])]:
            disk = dict(self.disk, **change)
            self.assertEqual(unavailable_reason(disk, [disk], {"sr0"}), "Mounted filesystem")

    def test_unsafe_storage(self):
        for change in [dict(type="rom"), dict(ro=True), dict(rm=True), dict(serial=""),
                       dict(size=1024), dict(type="loop")]:
            disk = dict(self.disk, **change)
            self.assertTrue(unavailable_reason(disk, [disk], {"sr0"}), str(change))
        self.assertEqual(unavailable_reason(self.disk, [self.disk], {"vda"}), "Live installation medium")
        self.assertEqual(unavailable_reason(dict(self.disk, rm=True), [self.disk], {"sr0"}), "Removable media")

    def test_inactive_storage_pool_is_rejected(self):
        for filesystem in ("linux_raid_member", "LVM2_member", "btrfs"):
            disk = dict(self.disk, children=[dict(name="vda1", fstype=filesystem)])
            with patch("target.read_rows", return_value=[disk]), \
                 patch("target.live_disks", return_value={"sr0"}), \
                 patch("target.disk_sequence", return_value="7"), \
                 patch("target.has_holders", return_value=False):
                self.assertFalse(inventory()[0]["available"], filesystem)

    def test_live_medium_is_identified_by_all_block_ancestors(self):
        volume = {"name": "dm-0", "maj:min": "253:0"}
        rows = [dict(name=name, type="disk", children=[dict(name=name + "1", children=[volume])])
                for name in ("sdb", "sdc")]
        with patch("target.subprocess.check_output", return_value="253:0\n"):
            self.assertEqual(live_disks(rows), {"sdb", "sdc"})
        with patch("target.subprocess.check_output",
                   side_effect=subprocess.CalledProcessError(1, "findmnt")):
            self.assertEqual(live_disks(rows), set())
        self.assertTrue(unavailable_reason(self.disk, [self.disk], set()))

    def test_validation(self):
        validate(self.form)
        validate(dict(self.form, password="x"))
        validate(dict(self.form, password="x"*511))
        validate(dict(self.form, password="é"*255 + "x"))
        for change in [dict(serial=""), dict(disk="sda1"), dict(diskseq="0"), dict(user="root"),
                       dict(full='"\n%post'), dict(zone="../etc"), dict(host="a\nb"),
                       dict(layout=";cmd"), dict(password=""), dict(password="\x7f"),
                       dict(password="x"*512), dict(password="é"*256), dict(password="\ud800")]:
            with self.assertRaises(ValueError):
                validate(dict(self.form, **change))

    def test_refuse_outside_live_guest(self):
        with patch.object(Path, "is_dir", return_value=False), self.assertRaises(ValueError):
            check_disk("EMPTY_DISK", "vda", "7")

    def test_confirmed_identity_must_match_privileged_inventory(self):
        row = dict(self.disk, available=True, live=False, diskseq="7")
        with patch.object(Path, "is_dir", return_value=True), \
             patch.object(Path, "read_text", side_effect=["rd.live.image", "64"] * 7), \
             patch("install.inventory", return_value=[row]), \
             patch("install.disk_sequence", return_value="7") as current_sequence, \
             patch("install.os.open", return_value=3) as open_device, \
             patch("install.os.close") as close_device:
            check_disk("EMPTY_DISK", "vda", "7")
            close_device.assert_called_once_with(3)
            open_device.assert_called_once()
            for change in (dict(name="vdb"), dict(diskseq="8"), dict(live=True),
                           dict(serial="OTHER_DISK"), dict(available=False)):
                saved = row.copy()
                row.update(change)
                with self.assertRaises(ValueError):
                    check_disk("EMPTY_DISK", "vda", "7")
                row.update(saved)
            current_sequence.return_value = "8"
            with self.assertRaises(ValueError):
                check_disk("EMPTY_DISK", "vda", "7")

    def test_kickstart_scope_and_post_install_checks(self):
        with tempfile.TemporaryDirectory() as work, patch("install.selected_packages", return_value=["bash"]):
            ks = Path(work) / "install.ks"
            hashed = hash_password("fixture")
            ks.write_text(kickstart(self.form, "vda", Path(work), work, hashed))
            handler = makeVersion()
            KickstartParser(handler).readKickstart(str(ks))
            user, = handler.user.userList
            self.assertTrue(user.isCrypted and user.password == hashed)
            self.assertEqual(user.groups, ["wheel"])
            self.assertTrue(handler.rootpw.lock)
            self.assertEqual(handler.ignoredisk.onlyuse, ["vda"])
            self.assertEqual(handler.clearpart.drives, ["vda"])
            self.assertEqual(handler.bootloader.bootDrive, "vda")
            self.assertTrue(handler.bootloader.leavebootorder)
            self.assertEqual({part.disk for part in handler.partition.partitions}, {"vda"})
            self.assertTrue(all(script.errorOnFail for script in handler.scripts))
            self.assertIn("diskseq", handler.scripts[0].script)
            self.assertTrue(handler.scripts[2].script.startswith("set -eu\n"))
            self.assertTrue(handler.scripts[2].script.rstrip().endswith("touch /var/lib/silen-install-verified"))
            self.assertIn("sudo -l -U observer", handler.scripts[2].script)
            self.assertIn("restorecon -F /\nmatchpathcon -V /", handler.scripts[2].script)
            self.assertIn("user_ok && root_locked", handler.scripts[3].script)
            self.assertTrue(handler.scripts[3].script.rstrip().endswith(f"touch {work}/verified"))

    def test_password_hashes_round_trip_without_truncation(self):
        crypt = ctypes.CDLL("libcrypt.so.2")
        crypt.crypt.argtypes = (ctypes.c_char_p, ctypes.c_char_p)
        crypt.crypt.restype = ctypes.c_char_p
        for password in ("x", " \"':$\\#é ", "é" * 255 + "x", "x" * 510 + "y"):
            hashed = hash_password(password).encode("ascii")
            self.assertTrue(crypt.crypt(password.encode(), hashed) == hashed)
            self.assertTrue(crypt.crypt((password[:-1] + "!").encode(), hashed) != hashed)
            self.assertTrue(hash_password(password).encode("ascii") != hashed)

    def test_password_verification_blocks_the_success_marker(self):
        with tempfile.TemporaryDirectory() as work, patch("install.selected_packages", return_value=["bash"]):
            root = Path(work)
            (root / "account.hash").write_text("expected\n")
            (root / "var/lib").mkdir(parents=True)
            (root / "var/lib/silen-install-verified").touch()
            (root / "etc").mkdir()
            ks = root / "install.ks"
            ks.write_text(kickstart(self.form, "vda", root, root, "$y$fixture"))
            handler = makeVersion()
            KickstartParser(handler).readKickstart(str(ks))
            verification = handler.scripts[-1].script.replace("/mnt/sysroot", work)
            for entry, root_hash, expected in (("", "!", False),
                                               ("observer:wrong:\n", "!", False),
                                               ("observer:expected:\n", "", False),
                                               ("observer:expected:\n", "!", True)):
                (root / "etc/shadow").write_text(f"root:{root_hash}:\n" + entry)
                result = subprocess.run(["/bin/sh", "-c", verification], capture_output=True)
                self.assertEqual(result.returncode == 0, expected)
                self.assertEqual((root / "verified").exists(), expected)

    def test_anaconda_relabels_before_password_write_and_fails_closed(self):
        events = []
        status = 0

        def relabel(command, args, *, root):
            events.append((command, args, root))
            return status

        users = SimpleNamespace(set_user_password=lambda *args: events.append(("password", *args)))
        util = SimpleNamespace(execWithRedirect=relabel)
        with patch("account.os.path.lexists", return_value=True), \
             patch.dict(sys.modules, {"pyanaconda.core": SimpleNamespace(users=users, util=util)}):
            fix_anaconda_account_labels()
        with patch("account.os.path.lexists", return_value=True):
            users.set_user_password("observer", "fixture", True, False, "/mnt/sysroot")
        self.assertEqual(events[0], ("restorecon", ["-Fv", "/etc/passwd", "/etc/shadow",
                                                    "/etc/group", "/etc/gshadow",
                                                    "/etc/passwd-", "/etc/shadow-", "/etc/group-",
                                                    "/etc/gshadow-", "/etc/.pwd.lock"], "/mnt/sysroot"))
        self.assertEqual(events[1][0], "password")
        status = 1
        with self.assertRaises(RuntimeError):
            users.set_user_password("observer", "fixture", True, False, "/mnt/sysroot")
        with self.assertRaises(RuntimeError):
            users.set_user_password("observer", "fixture", True, False, "/")
        self.assertEqual(len(events), 3)

    def test_anaconda_progress_and_credential_failure(self):
        self.assertEqual(anaconda_progress("Installing package.x86_64 (607/607)"),
                         ("Installing packages", 607, 607))
        self.assertEqual(anaconda_progress("Installing boot loader"),
                         ("Installing the boot loader",))
        self.assertEqual(anaconda_progress("Creating users"),
                         ("Creating the administrator account",))
        self.assertIsNone(anaconda_progress("Installing broken (3/2)"))
        with patch("install.log") as log, self.assertRaisesRegex(ValueError, "could not set"):
            run_logged([sys.executable, "-c",
                        'print("Unable to set password for new user: status=1 fixture")'],
                       None, "fixture")
        self.assertIn("[redacted]", log.call_args.args[0])
        self.assertNotIn("fixture", log.call_args.args[0])

    def test_anaconda_exit_with_inherited_output(self):
        # The helper inherits the pipe until the temporary directory goes away.
        with tempfile.TemporaryDirectory() as work:
            helper = ("import os,sys,time; start=time.monotonic()\n"
                      "while os.path.isdir(sys.argv[1]) and time.monotonic()-start<5: time.sleep(.02)")
            command = [sys.executable, "-c",
                       "import subprocess,sys; subprocess.Popen(sys.argv[1:]); "
                       "sys.stdout.write('Unable to set password for new user: status=1')",
                       sys.executable, "-c", helper, work]
            start = time.monotonic()
            with patch("install.log"), self.assertRaisesRegex(ValueError, "could not set"):
                run_logged(command, None, "fixture")
            self.assertLess(time.monotonic() - start, 3)

    def test_anaconda_uses_live_session_bus(self):
        with tempfile.TemporaryDirectory() as work:
            ks = Path(work) / "install.ks"
            with patch.dict("os.environ", {"PKEXEC_UID": "1000"}, clear=True), \
                 patch.object(Path, "is_socket", return_value=True):
                command, env = anaconda_command(ks)
            self.assertEqual(command[0], "/usr/bin/python3")
            self.assertEqual(command[2], "/usr/bin/anaconda")
            self.assertIn("--kickstart", command)
            self.assertNotIn("--liveinst", command)
            self.assertEqual(env["DBUS_SESSION_BUS_ADDRESS"], "unix:path=/run/user/1000/bus")
            self.assertEqual(env["XDG_RUNTIME_DIR"], "/run/user/1000")
            with patch.dict("os.environ", {"PKEXEC_UID": "1000"}, clear=True), \
                 patch.object(Path, "is_socket", return_value=False):
                command, env = anaconda_command(ks)
            self.assertEqual(command[:3], ["dbus-run-session", "--", "/usr/bin/python3"])
            self.assertNotIn("DBUS_SESSION_BUS_ADDRESS", env)


if __name__ == "__main__":
    unittest.main()
