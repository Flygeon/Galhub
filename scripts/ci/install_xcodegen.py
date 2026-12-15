"""Download the pinned, universal XcodeGen executable and verify its digest."""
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


def install(destination: Path, local_archive: Path | None = None):
    binary = destination / 'xcodegen' / 'bin' / 'xcodegen'
    if binary.is_file():
        print('XcodeGen already installed:', binary)
        return
    if destination.exists() and any(destination.iterdir()):
        raise ValueError('XcodeGen destination exists and is not a complete install')

    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='galhub-xcodegen-') as temporary:
        root = Path(temporary)
        archive = root / 'xcodegen.zip'
        if local_archive is None:
            request = urllib.request.Request(
                LOCK['xcodegen_archive_url'],
                headers={'User-Agent': 'Galhub-iOS-build'},
            )
            with urllib.request.urlopen(request, timeout=120) as incoming, archive.open('wb') as output:
                shutil.copyfileobj(incoming, output)
        else:
            shutil.copyfile(local_archive, archive)
        with archive.open('rb') as source:
            digest = hashlib.file_digest(source, 'sha256').hexdigest()
        if digest != LOCK['xcodegen_archive_sha256']:
            raise ValueError('XcodeGen archive SHA-256 mismatch')

        staging = root / 'unpacked'
        staging.mkdir()
        with zipfile.ZipFile(archive) as bundle:
            names = set()
            for member in bundle.infolist():
                path = PurePosixPath(member.filename)
                mode = member.external_attr >> 16
                if (
                    not path.parts
                    or path.parts[0] != 'xcodegen'
                    or path.is_absolute()
                    or '..' in path.parts
                    or chr(92) in member.filename
                    or stat.S_ISLNK(mode)
                    or member.filename in names
                ):
                    raise ValueError('Unsafe XcodeGen archive entry')
                names.add(member.filename)
            bundle.extractall(staging)

        staged_binary = staging / 'xcodegen' / 'bin' / 'xcodegen'
        if not staged_binary.is_file():
            raise ValueError('Official XcodeGen archive does not contain its executable')
        staged_binary.chmod(staged_binary.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
        if destination.exists():
            destination.rmdir()
        shutil.move(str(staging / 'xcodegen'), destination / 'xcodegen')
    print('Installed XcodeGen', LOCK['xcodegen_version'], 'with verified SHA-256')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--dest', type=Path, required=True)
    parser.add_argument('--archive', type=Path, help='Use a locally cached official release archive')
    arguments = parser.parse_args()
    install(arguments.dest.resolve(), arguments.archive)
