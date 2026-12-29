#!/usr/bin/env bash
# Renders a scene to PNG, also on a machine with no display and no GPU.
#   tools/shot.sh res://rooms/dev/gallery.tscn OUT_DIR [--only=a,b] [--wait=10] [--any=thing]
# SIZE=1280x720 and LIMIT=170 (seconds) can be set. At most two run at a time on one machine.
set -u
. "$(dirname "$0")/env.sh"
scene="$1"; out="$(mkdir -p "$2" && cd "$2" && pwd)"; shift 2
size="${SIZE:-1280x720}"
run=("$GODOT" --path "$ROOT/game" --fixed-fps 30 --audio-driver Dummy --resolution "$size" res://dev/shot.tscn -- "--scene=$scene" "--out=$out" "$@")
[ -n "${DISPLAY:-}" ] || run=(xvfb-run -a -s "-screen 0 ${size}x24" "${run[@]}")
while :; do
  for slot in 0 1; do
    exec 9>"/tmp/ql-render.$slot.lock"
    if flock -n 9; then
      timeout "${LIMIT:-170}" "${run[@]}" 2>&1 | grep -vE "^$|Godot Engine|^Vulkan|leaked at exit|at: cleanup"
      exit "${PIPESTATUS[0]}"
    fi
  done
  sleep 0.5
done
