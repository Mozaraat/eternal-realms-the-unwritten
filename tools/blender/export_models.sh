#!/usr/bin/env bash
# One-command reproducible path: Blender source -> assets/models/arcane_spire_tower.glb
#
#   bash tools/blender/export_models.sh
#
# Optional overrides:
#   BLENDER_EXE=/path/to/blender.exe bash tools/blender/export_models.sh
#   bash tools/blender/export_models.sh /tmp/custom_out.glb
#
# Runs headless only (--background). Deterministic: no seeds, no timestamps.
set -euo pipefail

BLENDER_EXE="${BLENDER_EXE:-C:/Program Files/Blender Foundation/Blender 5.1/blender.exe}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
if command -v cygpath >/dev/null 2>&1; then
	ROOT_WIN="$(cygpath -m "$ROOT")"
	OUT_WIN="$(cygpath -m "${1:-$ROOT/assets/models/arcane_spire_tower.glb}")"
else
	ROOT_WIN="$ROOT"
	OUT_WIN="${1:-$ROOT/assets/models/arcane_spire_tower.glb}"
fi

if [ ! -f "$BLENDER_EXE" ]; then
	echo "Blender not found: $BLENDER_EXE (set BLENDER_EXE)" >&2
	exit 1
fi

mkdir -p "$(dirname "$OUT_WIN")"
echo "== Blender headless build =="
echo "\"$BLENDER_EXE\" --background --factory-startup --python \"$ROOT_WIN/tools/blender/build_arcane_spire_tower.py\" -- \"$OUT_WIN\""
"$BLENDER_EXE" --background --factory-startup \
	--python "$ROOT_WIN/tools/blender/build_arcane_spire_tower.py" -- "$OUT_WIN"

echo "== Output =="
ls -l "$OUT_WIN"
if command -v md5sum >/dev/null 2>&1; then
	md5sum "$OUT_WIN"
fi
