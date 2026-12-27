#!/bin/bash
# Looks at every main road in the game, and notes what goes wrong. Look at build/tour/index.html afterwards; what the files there hold: scripts/record.gd
#   GODOT=/path/to/godot tools/tour.sh                 the quick one, a few minutes: PARTS games drive a part of the city each, without a window and as fast as the computer can (faults, data);
#                                                      then the game opens and takes a picture every 80 m and at each fault, without driving
#   GODOT=/path/to/godot tools/tour.sh --real          one car drives along everything in the window, as it is played, a picture every 25 seconds. Takes two to three hours
#        --minutes=5   only so long       --shots=10   a picture every 10 seconds     --hour=20   in the evening
#   GODOT=/path/to/godot tools/tour.sh --show          the same drive with all its waiting, to watch: four windows drive a part of the city each, faster than real time. About 40 minutes, 5 GB of memory
#   GODOT=/path/to/godot tools/tour.sh --drive-myself  you drive, it only takes the pictures
cd "$(dirname "$0")/.." || exit 1
G=${GODOT:-godot}; O=build/tour
[ "$1" = --drive-myself ] && { shift; exec "$G" --path . -- --shots=25 "$@"; }
[ "$1" = --real ] && { shift; exec "$G" --path . ${GPU:+--gpu-index $GPU} -- --tour --quit "$@"; }
if [ "$1" = --show ]; then # each window gets a quarter of the screen (SCREEN=1920x1080) and takes the next part when it is done
	shift; O=build/tour-show; N=${PARTS:-10}; rm -rf $O; mkdir -p $O; W=${SCREEN:-1920x1080}; H=$((${W#*x} / 2)); W=$((${W%x*} / 2)); trap 'trap - TERM INT; kill 0' TERM INT
	[ "$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)" -lt 7500 ] && { echo "less than 7.5 GB of memory free, not started"; exit 9; }
	for w in 0 1 2 3; do ( while n=$(flock $O/next.lock sh -c 'n=$(cat '$O'/next 2>/dev/null || echo 1); echo $((n + 1)) > '$O'/next; echo $n'); [ "$n" -le "$N" ]; do
		"$G" --display-driver x11 --path . ${GPU:+--gpu-index $GPU} --fixed-fps 30 --resolution $((W - 20))x$((H - 50)) --position $((w % 2 * W)),$((w / 2 * H)) -- --tour --quit --part=$n/$N --shots=25 --people=30 --out=res://$O/part-$n "$@" > $O/part-$n.log 2>&1 || { echo "part $n ended early"; [ -f $O/stop ] && break; }
	done ) & done; wait; grep -h "^TOUR\|SCRIPT ERROR" $O/part-*.log; exit 0
fi
free=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo); fit=$(( (free - 3000) / 900 )); [ $fit -gt 4 ] && fit=4; [ $fit -lt 1 ] && { echo "only $free MB of memory free, not started"; exit 9; } # a copy needs up to 900 MB; 3 GB stay free for everything else
JOBS=${JOBS:-$fit}; [ $JOBS -gt $fit ] && JOBS=$fit
trap 'trap - TERM INT; kill 0' TERM INT # whoever stops this stops all of its games
N=${PARTS:-10}; rm -rf $O/part-*; mkdir -p $O
seq "$N" | xargs -P "$JOBS" -I{} sh -c '"$0" --headless --fixed-fps 30 --path . -- --tour --quit --fast --part={}/'"$N"' --shots=99999 --people=30 --out=res://'$O'/part-{} "$@" > '$O'/part-{}.log 2>&1 || echo "part {} ended badly"' "$G" "$@" & wait $!
grep -h "^TOUR\|SCRIPT ERROR" $O/part-*.log
"$G" --path . ${GPU:+--gpu-index $GPU} --disable-vsync -- --tour --quit --stills=80 --with="$(ls -d $O/part-*/ | sed 's|^|res://|; s|/$||' | paste -sd,)" "$@" & wait $!; r=$?
for i in $(seq "$N"); do sed "s/^{/{\"part\":$i,/" $O/part-$i/events.jsonl; done > $O/events-of-the-parts.jsonl
exit $r
