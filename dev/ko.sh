#!/bin/bash
# Look at Tindle in real KOReader without the Kindle.
#   ko.sh up            start the container (KO_DIR = unpacked KOReader, KO_OUT = work folder, KO_PLUGIN = another copy of the plugin, KO_MORE = extra docker options)
#   ko.sh start|stop    start or stop KOReader inside it
#   ko.sh test          check the plugin's rules
#   ko.sh lua CODE      run Lua inside it
#   ko.sh tap X Y       tap; ko.sh shot NAME  save KO_OUT/shots/NAME.png; ko.sh log  recent log
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"
C=${C:-tindle-ko}
W=${W:-1272}; H=${H:-1696}  # what the Kindle itself reports
x() { docker exec -e DISPLAY=:99 $C "$@"; }
case "$1" in
up)
  docker rm -f $C >/dev/null 2>&1 || true
  docker run -d --name $C --init --add-host host.docker.internal:host-gateway \
    -v "$KO_DIR":/ko/dist -v "$KO_OUT":/ko/out -v "${KO_PLUGIN:-$HERE/tindle.koplugin}":/ko/dist/lib/koreader/plugins/tindle.koplugin -v "$HERE/website/test":/ko/names:ro -v "$HERE/tindle.koplugin":/ko/tested:ro -v "$HERE/looks":/ko/looks:ro \
    $KO_MORE ${IMAGE:-tindle-ko} Xvfb :99 -screen 0 ${W}x${H}x24 >/dev/null
  ;;
start)
  x pkill -f reader.lua || true
  docker exec -d -e DISPLAY=:99 -e EMULATE_READER_W=$W -e EMULATE_READER_H=$H -e EMULATE_READER_DPI=300 \
    -e SDL_VIDEODRIVER=x11 -e SDL_RENDER_DRIVER=software -e KO_MULTIUSER=1 -e HOME=/ko/out/home -e LC_ALL=C.UTF-8 -e TZ=America/Denver \
    $C sh -c 'mkdir -p $HOME/books; cd /ko/dist/lib/koreader && exec ./luajit reader.lua $HOME/books >/ko/out/ko.log 2>&1'
  for _ in $(seq 1 40); do x xdotool search --name . >/dev/null 2>&1 && break; sleep 0.25; done; sleep 1.5
  ;;
stop) x pkill -f reader.lua || true; for _ in $(seq 1 40); do x pgrep -f reader.lua >/dev/null || break; sleep 0.1; done ;;
tap) x xdotool mousemove "$2" "$3" mousedown 1 sleep 0.08 mouseup 1; sleep "${4:-0.7}" ;;
swipe) x xdotool mousemove "$2" "$3" mousedown 1 mousemove "$4" "$5" sleep 0.05 mouseup 1; sleep 0.8 ;;
shot) x import -window root /ko/out/shots/"$2".png ;;
test)  # always this folder's code, whatever copy KOReader is running
  python3 "$HERE/dev/test/clash.py"
  for f in main _meta $(cd "$HERE/tindle.koplugin" && ls app/*.lua | sed 's/\.lua$//'); do
    docker exec -w /ko/dist/lib/koreader $C ./luajit -e "assert(loadfile('/ko/tested/$f.lua'))"
  done
  for f in "$HERE"/looks/*/look.lua; do docker exec -w /ko/dist/lib/koreader $C ./luajit -e "assert(loadfile('/ko/looks/$(basename "$(dirname "$f")")/look.lua'))"; done
  for t in start plugin; do
    docker exec -i -w /ko/dist/lib/koreader -e TZ=America/Denver $C sh -c 'cat >/tmp/t.lua; ./luajit /tmp/t.lua 2>&1' <"$HERE/dev/test/${t}_test.lua" \
      | grep -v '^ffi\|^lib_\|monolibtic' >"$KO_OUT/$t.txt" || true
    tail -4 "$KO_OUT/$t.txt"
    grep -q "^$t good" "$KO_OUT/$t.txt" || { echo "$t: failed"; exit 1; }
  done
  node "$HERE/website/pack.mjs" tested  # from here on this exact version may be published
  ;;
lua)  # run a piece of Lua inside the KOReader that is open: ko.sh lua 'return 1 + 1' (needs dev/test/remote.lua in its patches folder)
  rm -f "$KO_OUT/said"; printf '%s' "$2" >"$KO_OUT/cmd.tmp"; mv "$KO_OUT/cmd.tmp" "$KO_OUT/cmd.lua"
  for _ in $(seq 1 ${3:-60}); do [ -f "$KO_OUT/said" ] && { cat "$KO_OUT/said"; exit 0; }; sleep 0.1; done; echo "no answer" ;;
log) docker exec $C tail -n "${2:-30}" /ko/out/ko.log ;;
*) sed -n 2,8p "$0" ;;
esac
