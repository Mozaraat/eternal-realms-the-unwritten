#!/usr/bin/env bash
# Reproducible Blender headless export -> assets/models/*.glb
#
#   bash tools/blender/export_models.sh
#
# Optional overrides:
#   BLENDER_EXE=/path/to/blender.exe bash tools/blender/export_models.sh
#   bash tools/blender/export_models.sh /tmp/custom_spire.glb
#
# Runs headless only (--background). Deterministic: no seeds, no timestamps.
set -euo pipefail

BLENDER_EXE="${BLENDER_EXE:-C:/Program Files/Blender Foundation/Blender 5.1/blender.exe}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
to_win() {
	if command -v cygpath >/dev/null 2>&1; then
		cygpath -m "$1"
	else
		printf '%s' "$1"
	fi
}

ROOT_WIN="$(to_win "$ROOT")"

if [ ! -f "$BLENDER_EXE" ]; then
	echo "Blender not found: $BLENDER_EXE (set BLENDER_EXE)" >&2
	exit 1
fi

export_one() {
	local script_rel="$1"
	local out_win="$2"
	mkdir -p "$(dirname "$out_win")"
	echo "== Blender headless build ($script_rel) =="
	"$BLENDER_EXE" --background --factory-startup \
		--python "$ROOT_WIN/$script_rel" -- "$out_win"
	ls -l "$out_win"
	if command -v md5sum >/dev/null 2>&1; then
		md5sum "$out_win"
	fi
}

if [ $# -ge 1 ]; then
	export_one "tools/blender/build_arcane_spire_tower.py" "$(to_win "$1")"
else
	export_one "tools/blender/build_arcane_spire_tower.py" "$(to_win "$ROOT/assets/models/arcane_spire_tower.glb")"
	export_one "tools/blender/build_overgrown_ruin_arch.py" "$(to_win "$ROOT/assets/models/overgrown_ruin_arch.glb")"
fi
