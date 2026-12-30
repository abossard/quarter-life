#!/usr/bin/env bash
# How the castle does with Metal: tools/metal.sh OUT [COMMIT...]. For a Mac. Draws some places in several ways, each in a game of its own, counts how often the
# graphics card did not answer within a second, and writes down what macOS says about it. With COMMITs it draws the same round as each of them did and
# as it is now, in turns, and tells which pictures stayed black: one machine is not like the other, and one time not like the next.
set -u
cd "$(dirname "$0")/.."
out="${1:-build/metal}"; mkdir -p "$out"; since="$(date '+%Y-%m-%d %H:%M:%S')"
here="$PWD"
try() {
  local name="$1" size="$2" from=$SECONDS; shift 2
  SIZE="$size" LIMIT=420 "$here/tools/shot.sh" res://boot/main.tscn "$out/$name" --shots=tour --fixture=res://dev/fixtures/keep.json --cost=1 "$@" > "$out/$name.log" 2>&1
  echo "== $name: $((SECONDS - from)) s, $(grep -c 'waiting for fence' "$out/$name.log") times no answer"
  grep -E "COST view|^[a-z_-]+ +[0-9]+ |^WHY|^[a-z][a-z0-9 .()]+ +[0-9.]+ +[0-9.]+ +[0-9.]+$" "$out/$name.log"
}
# What macOS says since a point in time, the most frequent first.
says() {
  log show --start "$1" --style compact --predicate 'eventMessage CONTAINS[c] "command buffer" OR eventMessage CONTAINS[c] "IOGPU" OR eventMessage CONTAINS[c] "GPU restart" OR eventMessage CONTAINS[c] "Caused GPU" OR (process == "kernel" AND eventMessage CONTAINS[c] "gpu")' 2>/dev/null > "$out/$2"
  sed -E 's/^[^ ]+ [^ ]+ +//; s/0x[0-9a-f]+/0x/g; s/[0-9]{3,}/N/g' "$out/$2" | sort | uniq -c | sort -rn | head -"$3" | cut -c1-300
}
# The same round through some places, as the castle in folder $2 draws it. Tells at which second a picture did not come and what stayed black.
round() {
  local name="$1" dir="$2" from; from="$(date '+%Y-%m-%d %H:%M:%S')"; shift 2
  SIZE=1920x1080 LIMIT=420 "$dir/tools/shot.sh" res://boot/main.tscn "$out/$name" --shots=tour --fixture=res://dev/fixtures/keep.json --warm=1 --pipes=1 "$@" \
    --only=bridge,facade,hall,well,room_castle-api,desk_w-builder,room_docs,desk_w-writer 2>&1 | perl -pe 'BEGIN { $| = 1; $t = time } $_ = sprintf("%4d ", time - $t) . $_' > "$out/$name.log"
  # A black picture packs to almost nothing.
  echo "== $name: $(grep -c 'waiting for fence' "$out/$name.log") times no answer; black: $(find "$out/$name" -name '*.png' -size -40k -exec basename {} .png \; | tr '\n' ' ')"
  awk '/waiting for fence/ { late = late " " $1 } / SHOT / { n = split($0, a, "/"); print "   " a[n] " at " $1 " s, no answer at" late; late = "" }' "$out/$name.log"
  says "$from" "$name.macos.log" 4
}
if [ $# -gt 1 ]; then
  . tools/env.sh
  for commit in "${@:2}"; do
    old="$PWD/build/$commit"
    [ -d "$old" ] || git worktree add --detach "$old" "$commit" || exit
    # The old ones keep their lines until they have many of them, and do not count.
    cp tools/shot.sh "$old/tools/"; cp game/dev/shot.gd "$old/game/dev/"
    [ -d "$old/game/.godot" ] || cp -cR game/.godot "$old/game/.godot" 2>/dev/null || cp -R game/.godot "$old/game/.godot"
    "$GODOT" --headless --path "$old/game" --import > "$out/import-$commit.log" 2>&1
  done
  for n in 1 2; do
    for commit in now "${@:2}"; do
      dir="$PWD/build/$commit"; [ "$commit" = now ] && dir="$PWD"
      round "$commit-$n" "$dir"
      # How Godot keeps order among what it sends to the card. In virtual Macs its usual way is broken: godotengine/godot issue 124859.
      GODOT_MTL_SYNC_MODE=none round "$commit-none-$n" "$dir"
    done
  done
  exit
fi
memory_pressure 2>/dev/null | tail -1
try hall 1920x1080 --only=hall --warm=1 --why=1
try hall-low 1920x1080 --only=hall --warm=1 --why=1 --quality=0
try room 1920x1080 --only=room_castle-api --warm=1 --why=1
try round 1920x1080 --only=bridge,facade,hall,well,room_castle-api,desk_w-builder,room_docs --warm=1
try hall-cold 1920x1080 --only=hall
memory_pressure 2>/dev/null | tail -1
says "$since" macos.log 25
