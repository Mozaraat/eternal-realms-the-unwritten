#!/usr/bin/env bash
# Requires Godot 4.7.2 and matching export templates for the selected platform.
# Usage: GODOT=/path/to/godot ./build.sh [windows|linux|macos|all]
set -euo pipefail
if [[ -z "${GODOT:-}" ]]; then
  if command -v godot >/dev/null 2>&1; then
    GODOT="$(command -v godot)"
  elif [[ -x "$HOME/OneDrive/Desktop/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64.exe" ]]; then
    GODOT="$HOME/OneDrive/Desktop/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64.exe"
  else
    echo "Godot was not found. Set GODOT to the Godot 4.7.2 executable." >&2
    exit 1
  fi
fi
TARGET="${1:-windows}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
case "$TARGET" in
  windows|linux|macos|all) ;;
  *) echo "Unknown target: $TARGET" >&2; exit 1 ;;
esac
mkdir -p build/windows build/linux build/macos
echo "== Importing resources =="
"$GODOT" --headless --path "$SCRIPT_DIR" --import
echo "== Startup check =="
"$GODOT" --headless --path "$SCRIPT_DIR" --quit 2>&1 | tee build/startup_log.txt
if [[ "$TARGET" == windows || "$TARGET" == all ]]; then
  echo "== Exporting Windows =="
  "$GODOT" --headless --path "$SCRIPT_DIR" --export-release "Windows Desktop" build/windows/EternalRealms.exe
  test -s build/windows/EternalRealms.exe
  build/windows/EternalRealms.exe --version
fi
if [[ "$TARGET" == linux || "$TARGET" == all ]]; then
  echo "== Exporting Linux =="
  "$GODOT" --headless --path "$SCRIPT_DIR" --export-release "Linux" build/linux/EternalRealms.x86_64
  test -s build/linux/EternalRealms.x86_64
fi
if [[ "$TARGET" == macos || "$TARGET" == all ]]; then
  echo "== Exporting macOS =="
  "$GODOT" --headless --path "$SCRIPT_DIR" --export-release "macOS" build/macos/EternalRealms.zip
  test -s build/macos/EternalRealms.zip
fi
echo "Done. Requested builds are in ./build"
