"""Pure tests. No block devices or installation subprocesses are opened."""
import sys
import unittest
from pathlib import Path
from unittest.mock import patch
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
from target import eligible
from install import validate, check_disk


class Safety(unittest.TestCase):
    def setUp(self):
        self.disk = dict(name="vda", type="disk", serial="EMPTY_DISK", size=22*1024**3, ro=False,
                         rm=False, mountpoints=[None], fstype=None, pttype=None)
        self.form = dict(user="observer", full="Silen Tester", host="observatory", serial="EMPTY_DISK",
                         confirm="EMPTY_DISK", lang="en_US.UTF-8", layout="us", zone="UTC", password="fixture-only-password")

    def test_unique_empty_disk(self):
        self.assertTrue(eligible(self.disk, [self.disk]))
        self.assertFalse(eligible(self.disk, [self.disk, dict(self.disk,name="vdb")]))

    def test_unsafe_storage(self):
        for change in [dict(children=[{}]), dict(type="rom"), dict(ro=True), dict(rm=True), dict(serial=""),
                       dict(mountpoints=["/"]),dict(fstype="ext4"),dict(pttype="gpt"),dict(size=1024)]:
            disk=dict(self.disk, **change)
            self.assertFalse(eligible(disk,[disk]),str(change))

    def test_confirmation_and_validation(self):
        validate(self.form)
        for change in [dict(confirm=""),dict(user="root"),dict(full='"\n%post'),dict(zone="../etc"),
                       dict(host="a\nb"),dict(layout=";cmd"),dict(password="x")]:
            with self.assertRaises(ValueError): validate(dict(self.form, **change))

    def test_refuse_outside_live_guest(self):
        with patch.object(Path,"is_dir",return_value=False), self.assertRaises(ValueError): check_disk("EMPTY_DISK")


if __name__ == "__main__":
    unittest.main()
