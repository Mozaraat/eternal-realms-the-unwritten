import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

project = Path(__file__).resolve().parent.parent
source = project / 'build' / 'windows' / 'EternalRealms.exe'
dist = project / 'dist'
folder_name = 'EternalRealms-Windows-x64'
package_dir = dist / folder_name
package_exe = package_dir / 'EternalRealms.exe'
archive_base = dist / folder_name
archive_path = archive_base.with_suffix('.zip')
report_path = dist / 'release_package.json'
default_godot = Path.home() / 'OneDrive' / 'Desktop' / 'Godot_v4.7.2-stable_win64.exe' / 'Godot_v4.7.2-stable_win64.exe'

godot = os.environ.get('GODOT_EXE', '') or shutil.which('godot') or (str(default_godot) if default_godot.exists() else '')
if not godot or not Path(godot).exists():
    print('RELEASE_PACKAGE FAIL Godot 4.7.2 executable was not found; set GODOT_EXE.')
    sys.exit(1)


def sha256(path):
    digest = hashlib.sha256()
    with path.open('rb') as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


if '--no-build' not in sys.argv:
    env = os.environ.copy()
    env['GODOT'] = godot
    print('RELEASE_PACKAGE BUILD starting', flush=True)
    built = subprocess.run(['cmd.exe', '/c', 'build.bat'], cwd=project, env=env)
    if built.returncode != 0:
        print('RELEASE_PACKAGE FAIL build.bat returned %d' % built.returncode)
        sys.exit(1)
if not source.exists():
    print('RELEASE_PACKAGE FAIL missing export artifact: %s' % source)
    sys.exit(1)

version = subprocess.run([str(source), '--version'], capture_output=True, text=True, timeout=60)
if version.returncode != 0 or '4.7.2' not in version.stdout:
    print('RELEASE_PACKAGE FAIL exported executable version check failed: %s' % (version.stdout or version.stderr))
    sys.exit(1)

if package_dir.exists():
    shutil.rmtree(package_dir)
package_dir.mkdir(parents=True)
shutil.copy2(source, package_exe)
with tempfile.TemporaryDirectory(prefix='eternal-realms-launch-', ignore_cleanup_errors=True) as runtime:
    env = os.environ.copy()
    env['APPDATA'] = str(Path(runtime) / 'appdata')
    env['LOCALAPPDATA'] = str(Path(runtime) / 'localappdata')
    Path(env['APPDATA']).mkdir(parents=True)
    Path(env['LOCALAPPDATA']).mkdir(parents=True)
    launch = subprocess.run(
        [str(package_exe), '--windowed', '--resolution', '1280x720', '--quit-after', '300'],
        capture_output=True,
        text=True,
        env=env,
        timeout=120,
    )
    if launch.returncode != 0:
        print('RELEASE_PACKAGE FAIL packaged launch exited %d\n%s\n%s' % (launch.returncode, launch.stdout, launch.stderr))
        sys.exit(1)

if archive_path.exists():
    archive_path.unlink()
shutil.make_archive(str(archive_base), 'zip', root_dir=dist, base_dir=folder_name)
if not archive_path.exists():
    print('RELEASE_PACKAGE FAIL archive was not created')
    sys.exit(1)

exe_hash = sha256(package_exe)
archive_hash = sha256(archive_path)
checksum_path = dist / (folder_name + '.sha256')
checksum_path.write_text('%s  %s\n%s  %s\n' % (exe_hash, package_exe.name, archive_hash, archive_path.name), encoding='ascii')
size_mb = archive_path.stat().st_size / (1024 * 1024)
report = {
    'schema_version': 1,
    'status': 'passed',
    'engine_version': version.stdout.strip(),
    'package_dir': str(package_dir),
    'archive': str(archive_path),
    'archive_size_mb': round(size_mb, 2),
    'executable_sha256': exe_hash,
    'archive_sha256': archive_hash,
    'launch_smoke': 'exit 0 with isolated app data',
}
report_path.write_text(json.dumps(report, indent=2), encoding='utf-8')
print('RELEASE_PACKAGE OK archive=%s size_mb=%.2f sha256=%s' % (archive_path, size_mb, archive_hash))