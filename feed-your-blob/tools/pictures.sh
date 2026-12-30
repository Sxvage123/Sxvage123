#!/bin/bash
# Plays short scenes with the real game code and draws what players would see, at phone, tablet,
# laptop, desktop and TV sizes. Pictures land in build/snapshots/hud. Takes about 90 seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/tools/bin:$PATH"
rm -rf build/snapshots
lune run tools/snapshot
python3 art/scene.py --icons > /dev/null & icons=$!
scenes=($(cd build/snapshots && ls *.json | sed 's/\.json//'))
half=$(((${#scenes[@]} + 1) / 2))
python3 art/scene.py "${scenes[@]:0:half}" > /dev/null & one=$!
python3 art/scene.py "${scenes[@]:half}" > /dev/null & two=$!
wait $icons; wait $one; wait $two
node tools/draw-hud.cjs
