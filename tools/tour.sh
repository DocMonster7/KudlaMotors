#!/bin/bash
# Looks at every main road in the game, and notes what goes wrong. Look at build/tour/index.html afterwards; what the files there hold: scripts/record.gd
#   GODOT=/path/to/godot tools/tour.sh                 the quick one, a few minutes: PARTS games drive a part of the city each, without a window and as fast as the computer can (faults, data);
#                                                      then the game opens and takes a picture every 80 m and at each fault, without driving
#   GODOT=/path/to/godot tools/tour.sh --real          one car drives along everything in the window, as it is played, a picture every 25 seconds. Takes two to three hours
#        --minutes=5   only so long       --shots=10   a picture every 10 seconds     --hour=20   in the evening
#   GODOT=/path/to/godot tools/tour.sh --drive-myself  you drive, it only takes the pictures
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; O=build/tour
[ "$1" = --drive-myself ] && { shift; exec "$G" --path . -- --shots=25 "$@"; }
[ "$1" = --real ] && { shift; exec "$G" --path . ${GPU:+--gpu-index $GPU} -- --tour --quit "$@"; }
free=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo); fit=$(( (free - 3000) / 900 )); [ $fit -gt 4 ] && fit=4; [ $fit -lt 1 ] && { echo "only $free MB of memory free, not started"; exit 9; } # a copy needs up to 900 MB; 3 GB stay free for everything else
JOBS=${JOBS:-$fit}; [ $JOBS -gt $fit ] && JOBS=$fit
trap 'trap - TERM INT; kill 0' TERM INT # whoever stops this stops all of its games
N=${PARTS:-10}; rm -rf $O/part-*; mkdir -p $O
seq "$N" | xargs -P "$JOBS" -I{} sh -c '"$0" --headless --fixed-fps 30 --path . -- --tour --quit --fast --part={}/'"$N"' --shots=99999 --people=30 --out=res://'$O'/part-{} "$@" > '$O'/part-{}.log 2>&1 || echo "part {} ended badly"' "$G" "$@" & wait $!
grep -h "^TOUR\|SCRIPT ERROR" $O/part-*.log
"$G" --path . ${GPU:+--gpu-index $GPU} --disable-vsync -- --tour --quit --stills=80 --with="$(ls -d $O/part-*/ | sed 's|^|res://|; s|/$||' | paste -sd,)" "$@" & wait $!; r=$?
for i in $(seq "$N"); do sed "s/^{/{\"part\":$i,/" $O/part-$i/events.jsonl; done > $O/events-of-the-parts.jsonl
exit $r
