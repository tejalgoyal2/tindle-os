#!/bin/bash
# Your own Kindle in a window nobody sees: the real KOReader, with the books and settings copied from it over USB.
#   kindle.sh make FOLDER   build it from such a copy (the copy itself isn't touched; keys and passwords stay behind)
#   kindle.sh up | down     switch it on (starts KOReader with this folder's Tindle) or off
#   kindle.sh again         restart KOReader in it
#   kindle.sh tap X Y | swipe X Y X2 Y2 | hold X Y | shot NAME | lua CODE | log [LINES]
# It can't show what only the real one has: how e-ink looks, the light, sleep, and what the battery does.
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"; V="$HERE/dev/kindle"; US="${US:-$V/us}"; OUT="${OUT:-$V/out}"; C=${C:-tindle-kindle}
x() { docker exec -e DISPLAY=:99 "$C" "$@"; }
run() {
  docker exec -d -e DISPLAY=:99 -e EMULATE_READER_W=1272 -e EMULATE_READER_H=1696 -e EMULATE_READER_DPI=300 -e SDL_VIDEODRIVER=x11 -e SDL_VIDEO_DRIVER=x11 -e SDL_RENDER_DRIVER=software \
    -e LC_ALL=C.UTF-8 -e TZ="${TZ_KINDLE:-America/Los_Angeles}" -e HOME=/tmp $MORE_ENV "$C" sh -c 'cd /mnt/us/koreader && exec ./luajit reader.lua -d /mnt/us/BUKS >/ko/out/ko.log 2>&1'
  for _ in $(seq 1 60); do x xdotool search --name . >/dev/null 2>&1 && break; sleep 0.25; done; sleep 2
}
case "$1" in
make)
  FROM="$2"; [ -d "$FROM/koreader" ] || { echo "No koreader folder in $FROM"; exit 1; }
  rm -rf "$US"; mkdir -p "$US" "$OUT/shots"
  for d in BUKS documents koreader ScreenSaversT fonts; do [ -e "$FROM/$d" ] && cp -cR "$FROM/$d" "$US/"; done
  K="$US/koreader"; L="$V/dist/lib/koreader"
  for p in libs ffi common luajit sdcv; do rm -rf "${K:?}/$p"; cp -cR "$L/$p" "$K/"; done # this computer's processor
  # What could reach your accounts doesn't come along: the website's key, and KOReader's own sign-ins.
  rm -rf "$K"/settings/{kosync,wallabag,opds,cloudstorage}.lua* "$K/rakuyomi" "$K/settings/tindle.lua.old" "$K/settings/settings.reader.lua.old"
  mkdir -p "$K/patches"; cp "$HERE/dev/test/remote.lua" "$K/patches/2-remote.lua"
  # Shut, pointed at nothing.
  python3 -I - "$K/settings/tindle.lua" <<'P'
import re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s, n = re.subn(r'\n *\["(key|token|password)"\] = [^\n]*', "", s)
open(p, "w", encoding="utf-8").write(s); print("left behind:", n, "keys")
P
  # This computer needs more memory for the same work, so KOReader's alarm would ring all day.
  sed -i '' 's/\["device_status_memory_alarm"\] = true/["device_status_memory_alarm"] = false/' "$K/settings.reader.lua"
  ;;
up)
  for l in "$HERE"/looks/*/; do rm -rf "$US/koreader/tindle/looks/$(basename "$l")"; cp -R "${l%/}" "$US/koreader/tindle/looks/"; done
  mkdir -p "$OUT/shots"; docker rm -f "$C" >/dev/null 2>&1 || true
  docker run -d --name "$C" --init --add-host host.docker.internal:host-gateway -v "$US":/mnt/us -v "$US":/mnt/base-us -v "$OUT":/ko/out -v "$V/dist":/ko/dist:ro \
    -v "${PLUGIN:-$HERE/tindle.koplugin}":/mnt/us/koreader/plugins/tindle.koplugin -v "$HERE/looks":/ko/looks:ro -v "$HERE/tindle.koplugin":/ko/tested:ro -v "$HERE/website/test":/ko/names:ro \
    tindle-ko Xvfb :99 -screen 0 1272x1696x24 >/dev/null
  run ;;
down) docker rm -f "$C" >/dev/null ;;
again) x pkill -f reader.lua || true; for _ in $(seq 1 40); do x pgrep -f reader.lua >/dev/null || break; sleep 0.1; done; x pkill -9 -f reader.lua || true; run ;; # the robot of dev/test/monkey.lua won't let it quit
tap) x xdotool mousemove "$2" "$3" mousedown 1 sleep 0.08 mouseup 1; sleep "${4:-0.7}" ;;
hold) x xdotool mousemove "$2" "$3" mousedown 1 sleep 0.9 mouseup 1; sleep 0.7 ;;
swipe) x xdotool mousemove "$2" "$3" mousedown 1 mousemove "$4" "$5" sleep 0.05 mouseup 1; sleep 0.8 ;;
shot) x import -window root -depth 8 "/ko/out/shots/$2.png" ;;
lua) rm -f "$OUT/said"; printf '%s' "$2" >"$OUT/cmd.tmp"; mv "$OUT/cmd.tmp" "$OUT/cmd.lua"
  for _ in $(seq 1 "${3:-80}"); do [ -f "$OUT/said" ] && { cat "$OUT/said"; exit 0; }; sleep 0.1; done; echo "no answer" ;;
log) tail -n "${2:-30}" "$OUT/ko.log" ;;
*) sed -n 2,8p "$0" ;;
esac
