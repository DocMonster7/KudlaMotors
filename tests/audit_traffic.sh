#!/bin/bash
# The traffic at random places and hours, four games side by side.   GODOT=... tests/audit_traffic.sh SEED COUNT   then prints what tests/audit_traffic.py says
cd "$(dirname "$0")/.." || exit 1; G=${GODOT:-godot}; s=${1:-1}; n=${2:-120}; j=${JOBS:-4}; rm -rf build/traffic; mkdir -p build/traffic
for k in $(seq "$j"); do timeout "${LIMIT:-100}" "$G" --headless --fixed-fps 30 --path . --script res://tests/audit_traffic.gd -- --people=${PEOPLE:-34} --seed=$((s * 100 + k)) --count=$(((n + j - 1) / j)) ${CARS:+--cars=$CARS} > build/traffic/$k.log 2>&1 & done; wait
grep -h "SCRIPT ERROR" -A1 build/traffic/*.log | head; python3 tests/audit_traffic.py
