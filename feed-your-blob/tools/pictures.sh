#!/bin/bash
# Plays short scenes with the real game code and draws what players would see, at phone, tablet,
# laptop, desktop and TV sizes. Pictures land in build/snapshots/hud. All of them take a few minutes.
# Usage: tools/pictures.sh [name filter]
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/tools/bin:$PATH"
rm -rf build/snapshots
if [ -n "${1:-}" ]; then lune run tools/snapshot "$1"; lune run tools/snapshot icons; else lune run tools/snapshot; fi
python3 art/scene.py --icons > /dev/null & icons=$!
scenes=($(cd build/snapshots && ls *.json | sed 's/\.json//'))
# Three at a time, each drawing every third scene.
workers=()
for start in 0 1 2; do
	mine=()
	for ((i = start; i < ${#scenes[@]}; i += 3)); do mine+=("${scenes[i]}"); done
	if [ ${#mine[@]} -gt 0 ]; then python3 art/scene.py "${mine[@]}" > /dev/null & workers+=($!); fi
done
wait $icons
for worker in "${workers[@]}"; do wait "$worker"; done
node tools/draw-hud.cjs
