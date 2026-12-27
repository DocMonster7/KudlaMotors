#!/bin/bash
# All checks, side by side, without a window. GODOT=/path/to/godot tests/run.sh [all | drive | people | city]   JOBS=10 at the same time, LIMIT=110 seconds for each
cd "$(dirname "$0")/.." || exit 1
export G=${GODOT:-godot} T=$(mktemp -d); bad=0; what=${1:-all}
"$G" --headless --path . --import >/dev/null 2>&1
{ [[ $what =~ all|city ]] && { echo "3menu 60 check_menu.gd"; echo "3flow 60 check_flow.gd"; echo "3lives 120 check_lives.gd"; echo "3evening 120 check_evening.gd"; echo "3cabins 60 check_cabins.gd"; for w in foot two car auto; do echo "3family-$w 60 check_family.gd -- --date=2025-03-07 --hour=19 --people=12 --cars=10 --way=$w"; done; echo "3lanes 60 check_lanes.gd"; echo "3sizes 60 check_sizes.gd"; echo "3parking 60 check_parking.gd"; echo "3register 60 check_register.gd"; echo "3memory 60 check_memory.gd -- --memory=user://check-city.cfg --people=30"; for w in "foot --trip=0" "foot --trip=1" "two --trip=0" "auto --trip=1" "bus --trip=0 --riding" "bus --trip=1 --riding"; do echo "3folk-$(echo $w | tr -d ' =-') 60 check_inhabitants.gd -- --people=12 --cars=10 --way=$w"; done; for h in 8 13; do echo "3buses$h 30 check_buses.gd -- --hour=$h --people=40"; done; echo "3player 120 check_player.gd -- --track"; echo "3city 120 check_city.gd"
    for p in 0,0 -290,690 -330,60 -300,-560 300,-60 -640,1050; do echo "4traffic$p 60 check_traffic.gd -- --at=$p --people=30 3"; done; }
  for i in data/vehicles/*.json; do i=$(basename "$i" .json); [[ $what =~ all|drive ]] && echo "1$i 120 check_drive.gd -- $i"; [[ $what =~ all|people ]] && echo "2$i 120 check_people.gd -- $i 30"; done; } |
  xargs -P "${JOBS:-10}" -L 1 sh -c 'f=$1; t=$2; c=$3; shift 3; timeout ${LIMIT:-110} "$G" --headless --fixed-fps $t --path . --script res://tests/$c "$@" >"$T/$f" 2>&1' sh
for f in "$T"/*; do grep -E '^[A-Z][A-Za-z -]*( at .*)?$|^  |failed|SCRIPT|gd:' "$f" | grep -v -E 'at: .*(cpp|core/)|^Godot|ObjectDB'; grep -q 'failed 0$' "$f" && ! grep -q 'SCRIPT ERROR' "$f" || { bad=1; echo "^^^ $(basename "$f") FAILS"; }; done
rm -r "$T"; [ $bad = 0 ] && echo "ALL CHECKS PASS ($what)" || echo "SOMETHING FAILS ($what)"; exit $bad
