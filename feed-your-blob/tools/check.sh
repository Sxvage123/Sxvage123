#!/bin/bash
# The one command that must pass before anything is called finished.
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/tools/bin:$PATH"
mkdir -p build
fail=0
python3 art/encode.py || fail=1
stylua src || fail=1
selene src & lint=$!
rojo build default.project.json -o build/FeedYourBlob.rbxlx > build/rojo.log 2>&1 & place=$!
lune run tests/run "$@" & tests=$!
wait $lint || { echo "LINT FAILED"; fail=1; }
wait $place || { echo "BUILD FAILED"; cat build/rojo.log; fail=1; }
wait $tests || { echo "TESTS FAILED"; fail=1; }
[ $fail = 0 ] && echo "ALL CHECKS PASSED"
exit $fail
