#!/usr/bin/env bash
# Runs the headless test suites and prints one line each, then a total.
#   tools/run_tests.sh                 every tests/test_*.gd
#   tools/run_tests.sh face_keys stairs  just those (with or without "test_")
# GODOT names the Godot binary (default: godot). Logs go to reports/tests/
# (git-ignored); a failing suite's first FAIL lines are printed. Exits 1 if any
# suite fails. Suites run one at a time: never run two Godot processes at once.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOGS="reports/tests"
mkdir -p "$LOGS"
names=()
for n in "$@"; do names+=("test_${n#test_}"); done
if [ ${#names[@]} -eq 0 ]; then
	for f in tests/test_*.gd; do names+=("$(basename "$f" .gd)"); done
fi
failed=0
for t in "${names[@]}"; do
	if [ ! -f "tests/$t.gd" ]; then echo "$t: no such suite"; failed=$((failed + 1)); continue; fi
	limit=600; [ "$t" = test_characters ] && limit=1200  # the long one
	start=$(date +%s)
	timeout "$limit" "$GODOT" --headless --path . --fixed-fps 60 -s "res://tests/$t.gd" > "$LOGS/$t.log" 2>&1
	code=$?
	took=$(( $(date +%s) - start ))
	if [ $code -eq 0 ]; then
		echo "$t: pass (${took}s)"
	else
		failed=$((failed + 1))
		why=$([ $code -eq 124 ] && echo "timed out" || echo "exit $code")
		echo "$t: FAIL, $why (${took}s), log $LOGS/$t.log"
		grep -m 5 -E "FAIL|SCRIPT ERROR" "$LOGS/$t.log" | sed 's/^/    /'
	fi
done
echo "${#names[@]} suites, $failed failing"
[ $failed -eq 0 ]
