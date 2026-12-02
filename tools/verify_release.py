import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

project = Path(__file__).resolve().parent.parent
runner = project / 'tools' / 'run_gameplay_tests.py'
report_path = project / 'captures' / 'validation' / 'release_verification.json'
default_godot = Path.home() / 'OneDrive' / 'Desktop' / 'Godot_v4.7.2-stable_win64.exe' / 'Godot_v4.7.2-stable_win64.exe'

godot = os.environ.get('GODOT_EXE', '')
if not godot:
    godot = shutil.which('godot') or ''
if not godot and default_godot.exists():
    godot = str(default_godot)
if not godot or not Path(godot).exists():
    print('RELEASE_VERIFICATION FAIL Godot 4.7.2 executable was not found; set GODOT_EXE.')
    sys.exit(1)

env = os.environ.copy()
env['GODOT_EXE'] = godot
env.setdefault('GAMEPLAY_TIMEOUT', '600')

steps = [
    ('script_audit', ['--audit']),
    ('gameplay_validation', []),
    ('release_playthrough', ['--scene=res://tools/release_playthrough.tscn']),
    ('visual_engineering', ['--scene=res://tools/engineer_slice_probe.tscn', '--visual']),
]

results = []
started = time.time()
for name, arguments in steps:
    command = [sys.executable, str(runner)] + arguments
    step_started = time.time()
    print('RELEASE_STEP START %s' % name, flush=True)
    completed = subprocess.run(command, cwd=project, env=env)
    duration = time.time() - step_started
    ok = completed.returncode == 0
    results.append({'name': name, 'status': 'passed' if ok else 'failed', 'duration_s': round(duration, 2)})
    print('RELEASE_STEP %s %s duration_s=%.2f' % (name, 'PASS' if ok else 'FAIL', duration), flush=True)
    if not ok:
        break

total = time.time() - started
report = {
    'schema_version': 1,
    'godot': godot,
    'status': 'passed' if len(results) == len(steps) and all(step['status'] == 'passed' for step in results) else 'failed',
    'duration_s': round(total, 2),
    'steps': results,
}
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report, indent=2), encoding='utf-8')
passed = report['status'] == 'passed'
print('RELEASE_VERIFICATION %s steps=%d/%d duration_s=%.2f report=%s' % (
    'OK' if passed else 'FAIL', sum(1 for step in results if step['status'] == 'passed'), len(steps), total, report_path
))
sys.exit(0 if passed else 1)