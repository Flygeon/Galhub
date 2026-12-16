"""Install pinned OFL fonts and apply the iOS source delta for iPhone builds."""
import argparse
import hashlib
import json
import shutil
import subprocess
import time
import urllib.request
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2]
LOCK = json.loads((PROJECT / 'config/ios-chinese.lock.json').read_text(encoding='utf-8'))
PATCH = PROJECT / 'patches/ios-chinese-resources.patch'
INTEGRATION_PATCH = PROJECT / 'patches/galhub-ios.patch'


def apply(source: Path, local_fonts: Path | None, fonts_only: bool = False):
    source = source.resolve(strict=True)
    identity = json.loads((source / 'SOURCE_ID.json').read_text(encoding='utf-8'))
    if identity['commit'] != LOCK['upstream']:
        raise ValueError('Adapter requires the pinned upstream revision')
    if hashlib.sha256(PATCH.read_bytes()).hexdigest() != LOCK['patch_sha256']:
        raise ValueError('Adapter SHA-256 mismatch')
    if not fonts_only:
        integration_hash = LOCK.get('integration_patch_sha256')
        if not integration_hash or hashlib.sha256(INTEGRATION_PATCH.read_bytes()).hexdigest() != integration_hash:
            raise ValueError('Galhub integration patch SHA-256 mismatch')
    git = ['git', '-c', 'core.autocrlf=false', 'apply', '--whitespace=error']
    if not fonts_only:
        subprocess.run([*git, '--check', str(PATCH)], cwd=source, check=True)
    files = {}
    for rel, expected in LOCK['files'].items():
        if fonts_only and rel.endswith('NotoSansCJKsc-Regular.otf'):
            continue
        if local_fonts:
            data = (local_fonts / Path(rel).name).read_bytes()
        else:
            url = f"https://raw.githubusercontent.com/notofonts/noto-cjk/{LOCK['font_commit']}/{rel}"
            for attempt in range(3):
                try:
                    with urllib.request.urlopen(url, timeout=90) as stream:
                        data = stream.read()
                    break
                except OSError:
                    if attempt == 2:
                        raise
                    time.sleep(2 ** attempt)
        if hashlib.sha256(data).hexdigest() != expected:
            raise ValueError('Font distribution SHA-256 mismatch: ' + rel)
        files[Path(rel).name] = data
    fonts = source / 'crates/siglus_scene_vm/assets/fonts'
    # The upstream include path ends in .ttf. The parser reads the format from the data.
    (fonts / 'default.ttf').write_bytes(files['NotoSansCJKjp-Regular.otf'])
    (source / 'Noto-OFL.txt').write_bytes(files['LICENSE'])
    if fonts_only:
        return
    subprocess.run([*git, str(PATCH)], cwd=source, check=True)
    (fonts / 'NotoSansCJKsc-Regular.otf').write_bytes(files['NotoSansCJKsc-Regular.otf'])
    shutil.copyfile(PROJECT / 'config/ios-chinese.lock.json', source / 'IOS_ADAPTER.json')
    if not fonts_only:
        subprocess.run([*git, '--check', str(INTEGRATION_PATCH)], cwd=source, check=True)
        subprocess.run([*git, str(INTEGRATION_PATCH)], cwd=source, check=True)
        air_dir = source / 'platform/ios/SiglusLauncher/SiglusLauncher/Air'
        air_dir.mkdir(parents=True, exist_ok=True)
        for name in [
            'AirPlayer.h', 'AirPlayer.m', 'AirPlayerBridge.swift', 'air.c', 'air.h',
            'generated_ux_config.h', 'stb_vorbis.c', 'LICENSE',
        ]:
            shutil.copyfile(PROJECT / 'ports/air' / name, air_dir / name)
    print('Applied iOS Chinese adapter', LOCK['patch_sha256'])


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('source', type=Path)
    parser.add_argument('--local-fonts', type=Path)
    parser.add_argument('--fonts-only', action='store_true', help='Install the fallback for macOS/Android only')
    args = parser.parse_args()
    apply(args.source, args.local_fonts, args.fonts_only)
