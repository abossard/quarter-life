#!/usr/bin/env bash
# How the castle does with Metal: tools/metal.sh OUT. For a Mac. Draws some places in several ways, each in a game of its own, counts how often the
# graphics card did not answer within a second, and writes down what macOS says about it.
set -u
cd "$(dirname "$0")/.."
out="${1:-build/metal}"; mkdir -p "$out"; since="$(date '+%Y-%m-%d %H:%M:%S')"
try() {
  local name="$1" size="$2" from=$SECONDS; shift 2
  SIZE="$size" LIMIT=420 tools/shot.sh res://boot/main.tscn "$out/$name" --shots=tour --fixture=res://dev/fixtures/keep.json --cost=1 "$@" > "$out/$name.log" 2>&1
  echo "== $name: $((SECONDS - from)) s, $(grep -c 'waiting for fence' "$out/$name.log") times no answer"
  grep -E "COST view|^[a-z_-]+ +[0-9]+ |^WHY|^[a-z][a-z0-9 .()]+ +[0-9.]+ +[0-9.]+ +[0-9.]+$" "$out/$name.log"
}
memory_pressure 2>/dev/null | tail -1
try hall 1920x1080 --only=hall --warm=1 --why=1
try hall-low 1920x1080 --only=hall --warm=1 --why=1 --quality=0
try room 1920x1080 --only=room_castle-api --warm=1 --why=1
try round 1920x1080 --only=bridge,facade,hall,well,room_castle-api,desk_w-builder,room_docs --warm=1
try hall-cold 1920x1080 --only=hall
memory_pressure 2>/dev/null | tail -1
log show --start "$since" --style compact --predicate 'eventMessage CONTAINS[c] "command buffer" OR eventMessage CONTAINS[c] "IOGPU" OR eventMessage CONTAINS[c] "GPU restart" OR eventMessage CONTAINS[c] "Caused GPU" OR (process == "kernel" AND eventMessage CONTAINS[c] "gpu")' 2>/dev/null > "$out/macos.log"
sed -E 's/^[^ ]+ [^ ]+ +//; s/0x[0-9a-f]+/0x/g; s/[0-9]{3,}/N/g' "$out/macos.log" | sort | uniq -c | sort -rn | head -25 | cut -c1-300
