#!/bin/bash
# Runs every spec file at the same time, one process each. Usage: tools/test.sh [name filter]
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="/opt/tools/bin:$PATH"
logs=$(mktemp -d)
for spec in tests/specs/*"${1:-}"*.spec.luau; do
	name=$(basename "$spec" .spec.luau)
	(lune run tests/run "$name.spec" > "$logs/$name" 2>&1; echo $? > "$logs/$name.code") &
done
wait
fail=0 passed=0
for code in "$logs"/*.code; do
	log=${code%.code}
	grep -E "^  " "$log" | grep -E "tests|slow"
	passed=$((passed + $(grep -oE "^[0-9]+ passed" "$log" | grep -oE "[0-9]+" || echo 0)))
	if [ "$(cat "$code")" != 0 ]; then
		fail=1
		grep -vE "^  [0-9]+-" "$log"
	fi
done
rm -rf "$logs"
echo "$passed tests passed"
exit $fail
