import atexit
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import threading

project = Path(__file__).resolve().parent.parent
sandbox = Path(tempfile.mkdtemp(prefix=project.name + '.gameplay-validation-'))
atexit.register(shutil.rmtree, sandbox, True)
executable = os.environ['GODOT_EXE']
excluded = {'backend', 'build', 'captures', 'dist', '.git', '.qoder', 'shader_cache', 'editor', 'node_modules'}
# Rebuild the mirror each run: a cache left from a different project silently
# hides global class names and makes every dependent script fail to parse.
if sandbox.exists():
    shutil.rmtree(sandbox)
for source, directories, files in os.walk(project):
    directories[:] = [name for name in directories if name not in excluded]
    relative = Path(source).relative_to(project)
    target = sandbox / relative
    target.mkdir(parents=True, exist_ok=True)
    for name in files:
        destination = target / name
        original = Path(source) / name
        shutil.copy2(original, destination)
config = (project / 'project.godot').read_text(encoding='utf-8')
if not re.search(r'^config/name=', config, flags=re.MULTILINE):
    raise SystemExit('Cannot isolate unknown project configuration')
config = re.sub(
    r'^config/name=.*$',
    'config/name="Eternal Realms Gameplay Validation"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="Eternal Realms Gameplay Validation"',
    config,
    count=1,
    flags=re.MULTILINE,
)
(sandbox / 'project.godot').write_text(config, encoding='utf-8')
timeout_seconds = int(os.environ.get('GAMEPLAY_TIMEOUT', '240'))
import_command = [executable, '--headless', '--path', str(sandbox), '--import']
try:
    imported = subprocess.run(import_command, capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=timeout_seconds)
except subprocess.TimeoutExpired as exc:
    partial = exc.stdout or ''
    if isinstance(partial, bytes):
        partial = partial.decode('utf-8', errors='replace')
    print(partial)
    print('TEST_FAIL asset import timed out after %ss' % timeout_seconds, file=sys.stderr)
    sys.exit(1)
print(imported.stdout)
print(imported.stderr, file=sys.stderr)
if imported.returncode != 0:
    print('TEST_FAIL asset import failed', file=sys.stderr)
    sys.exit(1)
visual = '--visual' in sys.argv
scene_arg = next((arg.split('=', 1)[1] for arg in sys.argv if arg.startswith('--scene=')), None)
quit_after_arg = next((arg.split('=', 1)[1] for arg in sys.argv if arg.startswith('--quit-after=')), None)
scene = scene_arg or ('res://tools/script_audit.tscn' if '--audit' in sys.argv else 'res://tools/gameplay_validation.tscn')
if not scene.startswith('res://'):
    raise SystemExit('Scene must be a res:// project path.')
expected_markers = {
    'res://tools/gameplay_validation.tscn': 'GAMEPLAY_VALIDATION checks=',
    'res://tools/script_audit.tscn': 'SCRIPT_AUDIT checked=',
    'res://tools/boot_flow.tscn': 'FLOW OK scene children=',
    'res://tools/probe_world_audit.tscn': 'AUDIT_RESULT checks=',
    'res://tools/polish_probe.tscn': 'POLISH_PROBE checks=',
    'res://tools/combat_feel_probe.tscn': 'COMBAT_PROBE checks=',
    'res://tools/terrain_collision_probe.tscn': 'TERRAIN_COLLISION_RESULT checks=',
    'res://tools/chunk_streaming_probe.tscn': 'CHUNK_STREAMING_RESULT checks=',
    'res://tools/engineer_slice_probe.tscn': 'ENGINEER_RESULT checks=',
    'res://tools/release_playthrough.tscn': 'RELEASE_PLAYTHROUGH checks=',
    'res://tools/physics_world_probe.tscn': 'PHYSICS_RESULT checks=',
    'res://tools/crowd_probe.tscn': 'PROBE_CROWD RESULT checks=',
    'res://tools/prop_rescue_probe.tscn': 'PROBE_PROPRESCUE RESULT checks=',
}
expected_marker_arg = next((arg.split('=', 1)[1] for arg in sys.argv if arg.startswith('--expect=')), None)
expected_marker = expected_marker_arg or expected_markers.get(scene)
if not expected_marker:
    raise SystemExit('No pass marker is configured for this scene; provide --expect=<marker>.')
game_args = [arg.split('=', 1)[1] for arg in sys.argv if arg.startswith('--game-args=')]
command = [executable] + (['--verbose'] if '--verbose' in sys.argv else []) + (['--quit-after', quit_after_arg] if quit_after_arg else []) + (['--windowed', '--resolution', '1280x720'] if visual else ['--headless']) + ['--path', str(sandbox), scene] + (['--'] + game_args if game_args else [])
process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace')
timed_out = False

def stop_process_tree():
    global timed_out
    timed_out = True
    subprocess.run(['taskkill', '/PID', str(process.pid), '/T', '/F'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

timer = threading.Timer(timeout_seconds, stop_process_tree)
timer.start()
output_lines = []
try:
    assert process.stdout is not None
    for line in iter(process.stdout.readline, ''):
        output_lines.append(line)
        print(line, end='', flush=True)
    returncode = process.wait()
finally:
    timer.cancel()
    if process.poll() is None:
        stop_process_tree()
        process.wait()
if (sandbox / 'captures/validation').exists():
    shutil.copytree(sandbox / 'captures/validation', project / 'captures/validation', dirs_exist_ok=True)
output = ''.join(output_lines)
if timed_out:
    print('TEST_FAIL timed out after %ss' % timeout_seconds, file=sys.stderr)
if expected_marker not in output:
    print('TEST_FAIL expected pass marker was not emitted: ' + expected_marker, file=sys.stderr)
sys.exit(0 if not timed_out and returncode == 0 and expected_marker in output and not re.search(r'SCRIPT ERROR:|ERROR:|VALIDATION_FAIL', output) else 1)
