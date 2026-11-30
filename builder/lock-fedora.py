#!/usr/bin/python3
"""Resolve the live package set against Fedora 45 GA and print SHA256SUMS."""
import argparse
import os
import tempfile
from pathlib import Path

import libdnf5

builder = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("--installed", action="store_true")
args = parser.parse_args()
os.chdir(builder)
with tempfile.TemporaryDirectory(dir="cache") as root:
    base = libdnf5.base.Base()
    config = base.get_config()
    config.installroot = str(Path(root).resolve())
    config.cachedir = str(builder / "cache/metadata")
    config.install_weak_deps = False
    base.get_vars().set("releasever", "45")
    base.setup()
    sack = base.get_repo_sack()
    sack.create_repos_from_file("/usr/share/dnf5/repos.d/fedora.repo")
    sack.load_repos(libdnf5.repo.Repo.Type_AVAILABLE)
    goal = libdnf5.base.Goal(base)
    selection = Path("config/packages.conf").read_text()
    if not args.installed:
        selection += Path("config/live-packages.conf").read_text()
    for line in selection.splitlines():
        if line and not line.startswith("#"):
            goal.add_install(line)
    transaction = goal.resolve()
    if transaction.get_problems():
        raise SystemExit("\n".join(transaction.get_resolve_logs_as_strings()))
    records = []
    for item in transaction.get_transaction_packages():
        package = item.get_package()
        checksum = package.get_checksum().get_checksum()
        if package.get_repo_id() != "fedora" or len(checksum) != 64:
            raise ValueError(package.get_nevra())
        records.append(f"{checksum}  {Path(package.get_location()).name}")
    print("\n".join(sorted(records, key=lambda row: row.split()[1])))
