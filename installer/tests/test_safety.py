"""Pure tests. No block devices or installation subprocesses are opened."""
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
from target import eligible, live_disk_name, unavailable_reason
from install import anaconda_command, validate, check_disk


class Safety(unittest.TestCase):
    def setUp(self):
        self.disk = dict(name="vda", type="disk", serial="EMPTY_DISK", size=22*1024**3, ro=False,
                         rm=False, mountpoints=[None], fstype=None, pttype=None, children=[])
        self.form = dict(user="observer", full="Silen Tester", host="observatory", serial="EMPTY_DISK",
                         lang="en_US.UTF-8", layout="us", zone="UTC", password="fixture-only-password")

    def test_unique_empty_disk(self):
        self.assertTrue(eligible(self.disk, [self.disk]))
        self.assertFalse(eligible(self.disk, [self.disk, dict(self.disk,name="vdb")]))

    def test_partitioned_disk_is_selectable(self):
        disk = dict(self.disk, pttype="gpt", fstype=None,
                    children=[dict(name="vda1", type="part", fstype="ext4", mountpoints=[None])])
        self.assertTrue(eligible(disk, [disk]))
        self.assertEqual(unavailable_reason(disk, [disk]), "")
        for name in ("sda", "nvme0n1"):
            disk = dict(self.disk, name=name, pttype="gpt", fstype=None,
                        children=[dict(name=name + "1", type="part", fstype="ext4", mountpoints=[None])])
            self.assertTrue(eligible(disk, [disk]), name)

    def test_mounted_storage_is_rejected(self):
        for change in [dict(mountpoints=["/"]),
                       dict(children=[dict(name="vda1", type="part", mountpoints=["/boot"])])]:
            disk = dict(self.disk, **change)
            self.assertFalse(eligible(disk, [disk]), str(change))
            self.assertEqual(unavailable_reason(disk, [disk]), "Mounted filesystem")

    def test_unsafe_storage(self):
        for change in [dict(type="rom"), dict(ro=True), dict(rm=True), dict(serial=""),
                       dict(size=1024), dict(type="loop")]:
            disk=dict(self.disk, **change)
            self.assertFalse(eligible(disk,[disk]),str(change))
        self.assertFalse(eligible(self.disk, [self.disk], "vda"))
        self.assertEqual(unavailable_reason(self.disk, [self.disk], "vda"), "Live installation medium")
        self.assertEqual(unavailable_reason(dict(self.disk, rm=True), [self.disk]), "Removable media")

    def test_live_medium_is_identified(self):
        rows = [dict(name="sdb", pkname=None, children=[dict(name="sdb1", pkname="sdb")])]
        with patch("target.subprocess.check_output", return_value="/dev/sdb1\n"):
            self.assertEqual(live_disk_name(rows), "sdb")
        with patch("target.subprocess.check_output",
                   side_effect=subprocess.CalledProcessError(1, "findmnt")):
            self.assertEqual(live_disk_name(rows), "")

    def test_validation(self):
        validate(self.form)
        validate(dict(self.form, password="x"))
        validate(dict(self.form, password="x"*4096))
        for change in [dict(serial=""),dict(user="root"),dict(full='"\n%post'),dict(zone="../etc"),
                       dict(host="a\nb"),dict(layout=";cmd"),dict(password=""),
                       dict(password="\x7f"),dict(password="x"*4097)]:
            with self.assertRaises(ValueError): validate(dict(self.form, **change))

    def test_refuse_outside_live_guest(self):
        with patch.object(Path,"is_dir",return_value=False), self.assertRaises(ValueError): check_disk("EMPTY_DISK")

    def test_physical_disk_is_accepted_after_live_checks(self):
        rows = [dict(self.disk, available=True, live=False)]
        with patch.object(Path,"is_dir",return_value=True), \
             patch.object(Path,"read_text",return_value="rd.live.image"), \
             patch("install.inventory",return_value=rows), \
             patch("install.live_disk_name",return_value=""), \
             patch("install.os.open",return_value=3), \
             patch("install.os.close"):
            self.assertEqual(check_disk("EMPTY_DISK"), "vda")
        rows[0]["live"] = True
        with patch.object(Path,"is_dir",return_value=True), \
             patch.object(Path,"read_text",return_value="rd.live.image"), \
             patch("install.inventory",return_value=rows), \
             patch("install.live_disk_name",return_value=""), \
             patch("install.os.open",return_value=3), \
             patch("install.os.close"):
            with self.assertRaises(ValueError): check_disk("EMPTY_DISK")
        rows[0]["live"] = False
        with patch.object(Path,"is_dir",return_value=True), \
             patch.object(Path,"read_text",return_value="rd.live.image"), \
             patch("install.inventory",return_value=rows), \
             patch("install.live_disk_name",return_value=""), \
             patch("install.os.open",return_value=3), \
             patch("install.os.close"):
            with self.assertRaises(ValueError): check_disk("OTHER_DISK")


    def test_anaconda_uses_live_session_bus(self):
        with patch.dict("os.environ", {"PKEXEC_UID":"1000"}, clear=True), \
             patch.object(Path,"is_socket",return_value=True):
            command, env = anaconda_command(Path("/tmp/install.ks"))
        self.assertEqual(command[0], "anaconda")
        self.assertEqual(env["DBUS_SESSION_BUS_ADDRESS"], "unix:path=/run/user/1000/bus")
        self.assertEqual(env["XDG_RUNTIME_DIR"], "/run/user/1000")
        with patch.dict("os.environ", {"PKEXEC_UID":"1000"}, clear=True), \
             patch.object(Path,"is_socket",return_value=False):
            command, env = anaconda_command(Path("/tmp/install.ks"))
        self.assertEqual(command[:3], ["dbus-run-session", "--", "anaconda"])
        self.assertNotIn("DBUS_SESSION_BUS_ADDRESS", env)


if __name__ == "__main__":
    unittest.main()
