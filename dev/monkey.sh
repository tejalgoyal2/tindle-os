#!/bin/bash
# Let robots loose in copies of a test home: monkey.sh SECONDS HOME [HOW MANY]
# BOOKS=1 monkey.sh ... only opens, zooms, turns and closes manga, as fast as it goes.
# HOME is a KO_OUT folder that already works. Nothing in it is changed; they get copies.
HERE="$(cd "$(dirname "$0")/.." && pwd)"; SECS=$1; FROM=$2; MANY=${3:-3}; bad=0
for i in $(seq 1 "$MANY"); do (
  D="$FROM-monkey${BOOKS:-0}$i"; rm -rf "$D"; cp -cR "$FROM" "$D"; mkdir -p "$D/home/.config/koreader/patches"
  rm -rf "$D/plugin/app"; cp -R "$HERE/tindle.koplugin/." "$D/plugin/"; rm -rf "$D/home/.config/koreader/tindle/builds"; mkdir -p "$D/home/.config/koreader/tindle/looks"; for l in "$HERE"/looks/*/; do rm -rf "$D/home/.config/koreader/tindle/looks/$(basename "$l")"; cp -R "$l" "$D/home/.config/koreader/tindle/looks/$(basename "$l")"; done
  sed -e "s/os.getenv(\"MONKEY\") or \"1\"/\"${SEED:-7}$i\"/" -e "s/os.getenv(\"BOOKS\")/\"${BOOKS:-0}\"/" "$HERE/dev/test/monkey.lua" > "$D/home/.config/koreader/patches/2-zz-monkey.lua"
  export C=tindle-monkey${BOOKS:-0}$i KO_OUT=$D KO_PLUGIN=$D/plugin KO_MORE="-v $D/us:/mnt/us"
  "$HERE/dev/ko.sh" up; "$HERE/dev/ko.sh" start; sleep "$SECS"
  alive=$(docker exec "$C" pgrep -fc 'luajit reader.lua'); echo "robot $i: alive=$alive, $(grep -c PROBLEM "$D/monkey.txt") problems, $(grep -c REVIVED "$D/monkey.txt") times brought back, $(grep windows "$D/monkey.txt" | tail -1 || true)"; grep -q windows "$D/monkey.txt" || echo "robot $i: DID NOTHING"
  grep SEEN "$D/monkey.txt" | tail -1 | cut -c1-420; grep PROBLEM "$D/monkey.txt" | cut -c1-260 | head -6; [ "$alive" = 0 ] && { tail -12 "$D/ko.log" | cut -c1-240; tail -8 "$D/steps.txt" | cut -c1-240; }
  docker rm -f "$C" >/dev/null ) & done; wait
