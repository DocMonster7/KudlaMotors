#!/bin/bash
# All checks, side by side, without a window. GODOT=/path/to/godot tests/run.sh
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; T=$(mktemp -d); bad=0
"$G" --headless --path . --import >/dev/null 2>&1
for i in auto car bus; do
  timeout 100 "$G" --headless --fixed-fps 120 --path . --script res://tests/check_drive.gd -- $i >"$T/1$i" 2>&1 &
  timeout 100 "$G" --headless --fixed-fps 120 --path . --script res://tests/check_people.gd -- $i 30 >"$T/2$i" 2>&1 &
done; wait
for f in "$T"/*; do grep -v -E '^$|^Godot' "$f"; grep -q 'failed 0$' "$f" && ! grep -q 'SCRIPT ERROR' "$f" || bad=1; done
rm -r "$T"; [ $bad = 0 ] && echo "ALL CHECKS PASS" || echo "SOMETHING FAILS"; exit $bad
