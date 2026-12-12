"""Transfer the shared ALSA payload from the staged live audio archive."""

import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import tomllib

out = Path(__file__).resolve().parents[1] / 'out'
spk = out / 'work/spk'
packages = out / 'packages'
audio = packages / 'silen-live-audio-1.0-1-x86_64.spk'
alsa = packages / 'alsa-lib-1.2.16.1-1-x86_64.spk'

with TemporaryDirectory(prefix='split-live-audio-', dir=packages) as temp:
    root = Path(temp)
    for name, archive in [('audio', audio), ('alsa', alsa)]:
        subprocess.run([spk, 'verify', archive], check=True)
        target = root / name
        target.mkdir()
        subprocess.run(
            ['tar', '--zstd', '-xf', archive, '--no-same-owner', '-C', target],
            check=True,
        )

    metadata = tomllib.loads((root / 'audio/metadata.toml').read_text())
    payload = root / 'audio/root'
    alsa_payload = root / 'alsa/root'
    shared = 0
    for other in alsa_payload.rglob('*'):
        if other.is_dir() and not other.is_symlink():
            continue
        relative = other.relative_to(alsa_payload)
        path = payload / relative
        if not path.exists() and not path.is_symlink():
            continue
        if other.is_symlink():
            same = path.is_symlink() and path.readlink() == other.readlink()
        else:
            same = (
                path.is_file() and not path.is_symlink()
                and path.stat().st_mode == other.stat().st_mode
                and path.read_bytes() == other.read_bytes()
            )
        if not same:
            raise SystemExit(f'Package payload conflict at {relative}')
        path.unlink()
        shared += 1
    if not shared:
        raise SystemExit('No shared ALSA paths found')

    metadata.pop('installed_size', None)
    metadata['release'] = 2
    metadata['depends'].append('alsa-lib')
    manifest = root / 'metadata.toml'
    manifest.write_text(''.join(f'{key} = {json.dumps(value)}\n' for key, value in metadata.items()))
    subprocess.run([spk, 'pack', manifest, payload], cwd=root, check=True)
    filename = 'silen-live-audio-1.0-2-x86_64.spk'
    subprocess.run([spk, 'verify', root / filename], check=True)
    (root / filename).replace(packages / filename)
    print(f'{shared} identical ALSA paths transferred to alsa-lib')
