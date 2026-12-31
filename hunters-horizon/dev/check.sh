#!/bin/bash
# Strict type check with the real Roblox API types, using both Luau type solvers.
# Usage: LSP=<luau-lsp binary> DEFS=<globalTypes.d.luau> check.sh
cd "$(dirname "$0")/.."
OUT=${OUT:-$(mktemp -d)}
python3 dev/project.py "$OUT/sourcemap.json"
for solver in false true; do
	"$LSP" analyze --definitions=@roblox="$DEFS" --sourcemap="$OUT/sourcemap.json" --platform=roblox \
		--no-flags-enabled --flag:LuauSolverV2=$solver src >"$OUT/solver-$solver.txt" 2>&1 &
done
wait
for solver in false true; do
	echo "== new solver: $solver, findings: $(grep -c -E 'TypeError|SyntaxError|Lint' "$OUT/solver-$solver.txt")"
	sed "s|^$PWD/||" "$OUT/solver-$solver.txt" | head -${LINES_MAX:-60}
done
