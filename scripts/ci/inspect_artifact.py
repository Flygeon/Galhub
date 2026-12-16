"""Inspect real native binaries before marking a candidate package successful."""
import json
import os
import plistlib
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

GAME_SUFFIXES = {'.pck', '.pak', '.chs', '.g00', '.g01', '.ovk', '.nwa', '.omv', '.sav', '.exe', '.dll',
                 '.dat', '.ogg', '.wav', '.mpg', '.wmv', '.mp4', '.webm', '.avi'}

def check_name(name):
    path = Path(name)
    if path.name.lower() == 'key.toml' or path.suffix.lower() in GAME_SUFFIXES:
        raise ValueError('Private game data or module in candidate: ' + name)

def defined_macho_symbols(data):
    if len(data) < 32 or struct.unpack_from('<I', data, 0)[0] != 0xFEEDFACF:
        raise ValueError('Expected a thin 64-bit little-endian Mach-O')
    ncmds = struct.unpack_from('<I', data, 16)[0]
    offset = 32
    symtab = None
    for _ in range(ncmds):
        if offset + 8 > len(data):
            raise ValueError('Truncated Mach-O load command')
        command, size = struct.unpack_from('<II', data, offset)
        if size < 8 or offset + size > len(data):
            raise ValueError('Invalid Mach-O load command size')
        if command == 0x2:
            if size < 24:
                raise ValueError('Invalid Mach-O symbol table command')
            symtab = struct.unpack_from('<IIII', data, offset + 8)
        offset += size
    if symtab is None:
        raise ValueError('Mach-O symbol table is missing')
    symoff, nsyms, stroff, strsize = symtab
    if symoff + nsyms * 16 > len(data) or stroff + strsize > len(data):
        raise ValueError('Mach-O symbol table is out of bounds')
    names = set()
    for index in range(nsyms):
        strx, symbol_type = struct.unpack_from('<IB', data, symoff + index * 16)
        if not strx or strx >= strsize or symbol_type & 0xE0 or (symbol_type & 0x0E) != 0x0E:
            continue
        start = stroff + strx
        end = data.find(b'\0', start, stroff + strsize)
        if end < 0:
            raise ValueError('Unterminated Mach-O symbol name')
        names.add(data[start:end].decode('utf-8', 'replace'))
    return names

def inspect_elf(data):
    if len(data) < 64 or data[:6] != b'\x7fELF\x02\x01':
        raise ValueError('Expected a little endian ELF64 shared library')
    if struct.unpack_from('<H', data, 18)[0] != 183:
        raise ValueError('Expected AArch64 ELF')
    if struct.unpack_from('<H', data, 16)[0] != 3:
        raise ValueError('Expected ELF shared object (ET_DYN)')
    offset = struct.unpack_from('<Q', data, 32)[0]
    entry_size, count = struct.unpack_from('<HH', data, 54)
    if entry_size < 56 or not count or offset + entry_size * count > len(data):
        raise ValueError('Invalid ELF program headers')
    alignments = []
    for index in range(count):
        base = offset + index * entry_size
        if struct.unpack_from('<I', data, base)[0] == 1:
            file_offset, virtual_address = struct.unpack_from('<QQ', data, base + 8)
            file_size, memory_size = struct.unpack_from('<QQ', data, base + 32)
            alignment = struct.unpack_from('<Q', data, base + 48)[0]
            alignments.append(alignment)
            if alignment < 16384 or alignment & (alignment - 1):
                raise ValueError('ELF LOAD alignment below 16 KB or not power of two')
            if file_offset % alignment != virtual_address % alignment:
                raise ValueError('ELF LOAD address/offset misalignment')
            if file_size > memory_size or file_offset + file_size > len(data):
                raise ValueError('ELF LOAD file segment out of bounds')
    if not alignments:
        raise ValueError('No ELF LOAD segments')
    return {'architecture': 'aarch64', 'load_alignments': alignments}

def inspect_macho(path):
    arches = subprocess.check_output(['lipo', '-archs', str(path)], text=True).strip().split()
    if arches != ['arm64']:
        raise ValueError('Expected arm64-only Mach-O: ' + path.name)
    links = subprocess.check_output(['otool', '-L', str(path)], text=True)
    for line in links.splitlines()[1:]:
        dependency = line.strip().split(' (', 1)[0]
        if dependency.startswith('/') and not dependency.startswith(('/usr/lib/', '/System/Library/')):
            raise ValueError('Non-system absolute library dependency')
    signature = subprocess.run(['codesign', '-d', str(path)], capture_output=True).returncode == 0
    return {'file': path.name, 'architectures': arches, 'signature_present': signature,
            'signature_verification': 'NOT_RUN'}

def inspect(target, artifact, output):
    report = {'target': target, 'signing_requested': False, 'game_assets_bundled': False}
    if target in ('ios', 'macos'):
        for file in artifact.rglob('*'):
            if file.is_file():
                check_name(file.relative_to(artifact).as_posix())
        prefix = artifact if target == 'ios' else artifact / 'Contents'
        info = plistlib.loads((prefix / 'Info.plist').read_bytes())
        binary = prefix / info['CFBundleExecutable'] if target == 'ios' else prefix / 'MacOS' / info['CFBundleExecutable']
        if target == 'ios' and info.get('CFBundleSupportedPlatforms') != ['iPhoneOS']:
            raise ValueError('This must be an iPhone device build, not a simulator')
        if target == 'ios':
            if (info.get('CFBundleIdentifier') != 'org.galport.rewriteplus.candidate'
                    or info.get('CFBundleDisplayName') != 'Galhub'
                    or info.get('CFBundleShortVersionString') != '1.3' or info.get('CFBundleVersion') != '5'
                    or not info.get('UIFileSharingEnabled') or not info.get('LSSupportsOpeningDocumentsInPlace')):
                raise ValueError('Unexpected iOS package identity or document sharing settings')
            fonts = Path('crates/siglus_scene_vm/assets/fonts')
            executable = binary.read_bytes()
            for face in ['NotoSansCJKsc-Regular.otf', 'default.ttf']:
                if (fonts / face).read_bytes() not in executable:
                    raise ValueError('Missing embedded font: ' + face)
            if (prefix / 'Noto-OFL.txt').read_bytes() != Path('Noto-OFL.txt').read_bytes():
                raise ValueError('Unexpected font license')
            # Parse the packaged Mach-O directly: Release builds make C/ObjC
            # definitions private externals, which `nm -g` intentionally hides.
            symbols = defined_macho_symbols(executable)
            if '_air_open' not in symbols or '_OBJC_CLASS_$_AirPlayer' not in symbols:
                raise ValueError('Galhub binary is missing the AIR runtime or player')
            air_folder = Path(__file__).resolve().parents[2] / 'ports/air'
            licenses = {
                'GalPort-MIT.txt': Path(__file__).resolve().parents[2] / 'licenses/GalPort-MIT.txt',
                'AIR-GalPort-MIT.txt': Path(__file__).resolve().parents[2] / 'licenses/GalPort-MIT.txt',
                'AIR-Scaffold-MIT.txt': air_folder / 'LICENSE',
                'stb_vorbis-MIT.txt': Path(__file__).resolve().parents[2] / 'licenses/stb_vorbis-MIT.txt',
            }
            for name, license_path in licenses.items():
                if (prefix / name).read_bytes() != license_path.read_bytes():
                    raise ValueError('Unexpected third-party license: ' + name)
            report.update(embedded_simplified_chinese_font=True, embedded_noto_jp=True,
                          integrated_engines=['siglus', 'air'], version=info['CFBundleShortVersionString'],
                          build=info['CFBundleVersion'], platform='iPhoneOS')
        report['binaries'] = [inspect_macho(binary)]
        if target == 'macos':
            report['binaries'].append(inspect_macho(prefix / 'Frameworks/libsiglus.dylib'))
        report['bundle_identifier'] = info['CFBundleIdentifier']
        report['signature_verification'] = 'NOT_RUN'
    elif target == 'android':
        report['native_libraries'] = {}
        with zipfile.ZipFile(artifact) as package:
            libraries = [name for name in package.namelist() if name.startswith('lib/') and name.endswith('.so')]
            if not {'lib/arm64-v8a/libsiglus.so', 'lib/arm64-v8a/libsiglus_jni.so'}.issubset(libraries):
                raise ValueError('Missing engine or JNI library')
            for name in package.namelist():
                check_name(name)
                if name.startswith('META-INF/') and Path(name).suffix.upper() in {'.RSA', '.SF', '.DSA', '.EC'}:
                    raise ValueError('Unexpected Android JAR signature')
            for name in libraries:
                if not name.startswith('lib/arm64-v8a/'):
                    raise ValueError('Unexpected non-arm64 ABI')
                report['native_libraries'][name] = inspect_elf(package.read(name))
        if b'APK Sig Block 42' in artifact.read_bytes():
            raise ValueError('Unexpected Android APK signing block')
        lock = json.loads((Path(__file__).resolve().parents[2] / 'config/native-candidate.lock.json').read_text())
        sdk = Path(os.environ.get('ANDROID_SDK_ROOT') or os.environ['ANDROID_HOME'])
        subprocess.run([str(sdk / 'build-tools' / lock['android_build_tools'] / 'zipalign'),
                        '-c', '-P', '16', '-v', '4', str(artifact)], check=True, capture_output=True)
        report['zipalign_16kb'] = 'PASS'
        report['signature_verification'] = 'NOT_APPLICABLE'
    else:
        raise ValueError('Unknown target')
    (output / 'artifact-inspection.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')

if __name__ == '__main__':
    inspect(sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]))
