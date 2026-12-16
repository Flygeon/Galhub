"""Export a small allowlisted CI repository; never recursively copy the project."""
import argparse
import hashlib
import json
import shutil
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2]
FILES = [
    '.github/workflows/native-candidate.yml',
    'README.md',
    'LICENSE',
    'licenses/GalPort-MIT.txt',
    'licenses/Noto-OFL.txt',
    'licenses/stb_vorbis-MIT.txt',
    '.gitignore',
    'game.toml',
    'config/native-candidate.lock.json',
    '.gitattributes',
    'config/ios-chinese.lock.json',
    'patches/ios-chinese-resources.patch',
    'patches/galhub-ios.patch',
    'ports/air/AirPlayer.h',
    'ports/air/AirPlayer.m',
    'ports/air/AirPlayerBridge.swift',
    'ports/air/LICENSE',
    'ports/air/air.c',
    'ports/air/air.h',
    'ports/air/generated_ux_config.h',
    'ports/air/stb_vorbis.c',
    'scripts/ci/apply_ios.py',
    'scripts/ci/check_resources.rs',
    'scripts/ci/test_ios_library.py',
    'scripts/ci/test_ios_touch.swift',
    'config/perf_policy.toml',
    'docs/CANDIDATE_NOTICE.txt',
    'docs/CI_BUILD.md',
    'docs/DEVICE_ACCEPTANCE.md',
    'scripts/ci/fetch_engine.py',
    'scripts/ci/setup.sh',
    'scripts/ci/install_xcodegen.py',
    'scripts/ci/build.sh',
    'scripts/ci/inspect_artifact.py',
    'scripts/ci/record_result.py',
    'scripts/ci/prepare_upload.py',
]

def prepare(destination):
    if destination.exists():
        raise ValueError('Destination exists; preserve earlier export')
    for name in FILES:
        source = PROJECT / name
        if not source.is_file() or source.is_symlink():
            raise ValueError('Missing or symlinked allowlist entry: ' + name)
    destination.mkdir(parents=True)
    manifest = []
    for name in FILES:
        source = PROJECT / name
        target = destination / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
        with target.open('rb') as handle:
            digest = hashlib.file_digest(handle, 'sha256').hexdigest()
        manifest.append({'path': name, 'bytes': target.stat().st_size, 'sha256': digest})
    (destination / 'UPLOAD_MANIFEST.json').write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8', newline='\n')
    print(json.dumps({'files': len(manifest), 'bytes': sum(f['bytes'] for f in manifest),
                      'contains_game_assets': False, 'uploaded': False}, indent=2))

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--dest', type=Path, required=True)
    args = parser.parse_args()
    prepare(args.dest.resolve())
