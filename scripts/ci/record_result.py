"""Record only stages actually completed by this job; never qualify a release."""
import hashlib
import json
import os
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path

target, job_status, destination = sys.argv[1:]
out = Path(destination)
out.mkdir(exist_ok=True, parents=True)

def status(stage):
    if (out / (stage + '.ok')).is_file():
        return 'PASS'
    return 'FAIL' if (out / (stage + '.started')).is_file() else 'NOT_RUN'

artifacts = []
for path in sorted(out.iterdir()):
    if path.is_file() and path.suffix in {'.ipa', '.apk', '.zip'}:
        with path.open('rb') as handle:
            digest = hashlib.file_digest(handle, 'sha256').hexdigest()
        artifacts.append({'file': path.name, 'bytes': path.stat().st_size, 'sha256': digest})
lock = json.loads((Path(__file__).resolve().parents[2] / 'config/native-candidate.lock.json').read_text())
result = {'schema_version': 1, 'target': target, 'scope': 'galhub_ios_multi_game_candidate' if target == 'ios' else 'upstream_engine_candidate_only',
          'created_at_utc': datetime.now(timezone.utc).isoformat(), 'run_nonce': str(uuid.uuid4()),
          'github_run_id': os.environ.get('GITHUB_RUN_ID'),
          'recipe_commit': os.environ.get('GITHUB_SHA'), 'engine_commit': lock['commit'],
          'job_status': job_status, 'host_tests': status('host-tests'),
          'host_test_scope': ('Gameexe parser; iOS library migration and backup; AIR folder discovery and engine dispatch; resource selection, image decoding, Chinese glyph outlines, touch scheduling and coordinates, cursor suppression and cancelled presses' if target == 'ios' else 'Gameexe parser on macOS only'),
          'target_compile_link': status('compile-link'), 'artifact_inspection': status('inspection'),
          'internal_package': status('package'),
          'artifacts': artifacts, 'device_functionality': 'NOT_RUN', 'device_performance': 'NOT_RUN',
          'galport_shell_integration': 'NOT_RUN', 'game_compatibility': 'NOT_RUN',
          'signing_requested': False, 'signature_verification': 'NOT_RUN',
          'formal_approval': 'NOT_RUN', 'release_ready': False}
if result['internal_package'] == 'PASS' and not artifacts:
    raise ValueError('Package marker without a real artifact')
(out / 'result.json').write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
digest_lines = []
for path in sorted(out.iterdir()):
    if path.is_file() and path.name != 'SHA256SUMS':
        with path.open('rb') as handle:
            digest_lines.append(hashlib.file_digest(handle, 'sha256').hexdigest() + '  ' + path.name)
(out / 'SHA256SUMS').write_text('\n'.join(digest_lines) + '\n', encoding='utf-8')
summary = os.environ.get('GITHUB_STEP_SUMMARY')
if summary:
    with open(summary, 'a', encoding='utf-8') as handle:
        handle.write('### Galhub multi-game build: ' + target + '\n\n')
        for key in ['host_tests', 'target_compile_link', 'internal_package', 'device_functionality',
                    'device_performance', 'formal_approval']:
            handle.write('- ' + key + ': ' + result[key] + '\n')
        for artifact in artifacts:
            handle.write('- ' + artifact['file'] + ': SHA256 ' + artifact['sha256'] + '\n')
        handle.write('\nDevice functionality, performance and release approval require separate verification.\n')
print(json.dumps(result, indent=2))
