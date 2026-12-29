#!/usr/bin/env bash
# Imports assets, loads every script and scene, and runs the Godot tests. Go tests: go test ./...
#   tools/check.sh                 everything; groups of modules run side by side (JOBS=3)
#   tools/check.sh ui level        only the tests of these folders of game/
#   TEST=sleep tools/check.sh ui   and of these only the tests with "sleep" in their name
#   PLAIN=1 tools/check.sh level   the same with what is built for the renderer of browsers
set -u
. "$(dirname "$0")/env.sh"
LIMIT="${LIMIT:-300}"; JOBS="${JOBS:-3}"
REAL=" characters audio level boot rooms "   # sound, and pathfinding on its own threads, take real time; the rest runs on game time
logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT

# One group in a process of its own. It gets its own home, because tests change the settings that Godot keeps there.
group() {
  local home="$logs/home-$1" clock=(--fixed-fps 60) m status
  for m in ${1//,/ }; do case "$REAL" in *" $m "*) clock=() ;; esac; done
  mkdir -p "$home"
  HOME="$home" XDG_DATA_HOME="$home/data" timeout -k 5 "$LIMIT" "$GODOT" --headless ${clock[@]+"${clock[@]}"} --path "$ROOT/game" --script res://dev/check.gd -- "--only=$1" "--test=${TEST:-}" "--plain=${PLAIN:-0}" >"$logs/$1.raw" 2>&1
  status=$?
  { grep -vE "^$|^> |Godot Engine|leaked at exit|at: cleanup" "$logs/$1.raw"
    [ "$status" -ne 124 ] && [ "$status" -ne 142 ] || echo "FAIL $1: not done after $LIMIT s, it was at$(grep "^> " "$logs/$1.raw" | tail -1 | cut -c2-)"; } >"$logs/$1.log"
  echo "$status" >"$logs/$1.status"
}

timeout "$LIMIT" "$GODOT" --headless --path "$ROOT/game" --import 2>&1 | grep -E "ERROR|SCRIPT|Parse" | head -40
if [ $# -gt 0 ]; then
  groups=("$(IFS=,; echo "$*")")
else
  # Slow ones first. Every other folder with tests goes into the last group.
  groups=(characters level,boot rooms audio station,director)
  known=",none,$(IFS=,; echo "${groups[*]}"),"
  rest=()
  for d in "$ROOT"/game/*/; do
    d="$(basename "$d")"
    [ -n "$(find "$ROOT/game/$d" -path '*/tests/test_*.gd' | head -1)" ] || continue
    case "$known" in *",$d,"*) ;; *) rest+=("$d") ;; esac
  done
  groups+=("$(IFS=,; echo "${rest[*]}")" none)
fi
for g in "${groups[@]}"; do
  while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do sleep 0.3; done
  group "$g" &
done
wait
bad=0
for g in "${groups[@]}"; do
  cat "$logs/$g.log"
  [ "$(cat "$logs/$g.status")" = 0 ] || bad=1
done
exit "$bad"
