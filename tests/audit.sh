#!/bin/bash
# The check in the running game: tests/audit.sh [seed] [places]. Then look at build/audit/sheet-*.jpg
cd "$(dirname "$0")/.."; o=build/audit; rm -f $o/[0-9]*.json $o/[0-9]*.jpg $o/sheet-*.jpg; mkdir -p $o
timeout -k 2 ${LIMIT:-300} gamescope --backend headless -W 1067 -H 600 -r 240 -- "${GODOT:-godot}" --path . --gpu-index ${GPU:-1} --disable-vsync --script res://tests/audit.gd -- --clean ${EVERYTHING:+--everything} --seconds=99999 --seed=${1:-1} --count=${2:-120} --out=$o 2>&1 | grep -E "AUDIT|SCRIPT|gd:|SHADER"
