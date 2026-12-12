#!/usr/bin/bash
set -euo pipefail
source "$(dirname "$0")/install-system"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
source_root=$work/source
target_root=$work/target
mkdir -p "$source_root"/{etc,usr/bin,dev,proc,sys,run,tmp,home,var/lib/spk,var/log,etc/NetworkManager/system-connections} "$target_root"
printf '%s\n' 'installed package records' > "$source_root/var/lib/spk/installed.json"
printf '%s\n' 'binary fixture' > "$source_root/usr/bin/sudo"
chmod 4755 "$source_root/usr/bin/sudo"
ln -s usr/bin "$source_root/bin"
ln "$source_root/usr/bin/sudo" "$source_root/usr/bin/linked"
touch "$source_root"/{dev,proc,sys,run,tmp,home,var/log}/live-state
touch "$source_root/etc/NetworkManager/system-connections/private.nmconnection"
python3 - "$source_root/usr/bin/sudo" <<'PY'
import os
import sys
os.setxattr(sys.argv[1], 'user.silen-test', b'preserved')
PY
extract_system "$source_root" "$target_root"
cmp "$source_root/var/lib/spk/installed.json" "$target_root/var/lib/spk/installed.json"
test "$(stat -c '%u:%g:%a' "$source_root/usr/bin/sudo")" = "$(stat -c '%u:%g:%a' "$target_root/usr/bin/sudo")"
test "$(readlink "$target_root/bin")" = usr/bin
test "$target_root/usr/bin/linked" -ef "$target_root/usr/bin/sudo"
for path in dev proc sys run tmp home var/log etc/NetworkManager/system-connections; do
    test ! -e "$target_root/$path"
done
python3 - "$target_root/usr/bin/sudo" <<'PY'
import os
import sys
assert os.getxattr(sys.argv[1], 'user.silen-test') == b'preserved'
PY
printf '%s\n' 'Extraction preserved ownership, modes, links, xattrs and SPK records and excluded live state.'
