"""Download only the pinned public engine source; never consume game data."""
import argparse
import hashlib
import json
import shutil
import stat
import tempfile
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

PROJECT = Path(__file__).resolve().parents[2]
LOCK = json.loads((PROJECT / 'config/native-candidate.lock.json').read_text(encoding='utf-8'))

def fetch(dest: Path, archive: Path | None = None):
    if dest.exists():
        raise ValueError('Destination already exists; use a fresh build directory')
    with tempfile.TemporaryDirectory(prefix='siglus-source-') as temporary:
        bundle = Path(temporary) / 'source.zip'
        if archive:
            shutil.copyfile(archive, bundle)
        else:
            request = urllib.request.Request(LOCK['archive_url'], headers={'User-Agent': 'GalPort-project-probe'})
            with urllib.request.urlopen(request, timeout=120) as incoming, bundle.open('wb') as output:
                shutil.copyfileobj(incoming, output)
        with bundle.open('rb') as handle:
            if hashlib.file_digest(handle, 'sha256').hexdigest() != LOCK['archive_sha256']:
                raise ValueError('Engine source SHA256 mismatch')
        prefix = 'siglus_rs-' + LOCK['commit']
        with zipfile.ZipFile(bundle) as source:
            names = set()
            for member in source.infolist():
                rel = PurePosixPath(member.filename)
                if (not rel.parts or rel.parts[0] != prefix or rel.is_absolute()
                    or '..' in rel.parts or chr(92) in member.filename
                    or stat.S_ISLNK(member.external_attr >> 16)):
                    raise ValueError('Unsafe source archive entry')
                if member.filename in names:
                    raise ValueError('Duplicate source archive entry')
                names.add(member.filename)
            # The adapter supplies a verified Noto font at the original include path.
            fallback = prefix + '/crates/siglus_scene_vm/assets/fonts/default.ttf'
            source.extractall(temporary, members=[n for n in source.namelist() if n != fallback])
        shutil.move(str(Path(temporary) / prefix), dest)
    if not (dest / 'Cargo.lock').is_file():
        raise ValueError('Pinned source must contain Cargo.lock')
    (dest / 'SOURCE_ID.json').write_text(json.dumps(LOCK, indent=2) + '\n', encoding='utf-8')
    print('Verified public engine source:', LOCK['commit'])

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--dest', type=Path, required=True)
    parser.add_argument('--archive', type=Path, help='Use an already downloaded source archive')
    args = parser.parse_args()
    fetch(args.dest.resolve(), args.archive)
