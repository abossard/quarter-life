#!/usr/bin/env bash
# Renders a scene to PNG, also on a machine with no display and no GPU.
#   tools/shot.sh res://rooms/dev/gallery.tscn OUT_DIR [--only=a,b] [--wait=10] [--any=thing]
# SIZE=1280x720 and LIMIT=170 (seconds) can be set. At most two run at a time on one machine.
set -u
. "$(dirname "$0")/env.sh"
scene="$1"; out="$(mkdir -p "$2" && cd "$2" && pwd)"; shift 2
size="${SIZE:-1280x720}"
run=("$GODOT" --path "$ROOT/game" --fixed-fps 30 --audio-driver Dummy --resolution "$size" res://dev/shot.tscn -- "--scene=$scene" "--out=$out" "$@")
if [ "$(uname -s)" = Darwin ]; then
  # A Mac has a screen and a GPU: a window opens, and there is no need to queue.
  timeout -k 5 "${LIMIT:-170}" "${run[@]}" 2>&1 | grep -vE "^$|Godot Engine|^Metal|^Vulkan|leaked at exit|at: cleanup"
  exit "${PIPESTATUS[0]}"
fi
[ -n "${DISPLAY:-}" ] || run=(xvfb-run -a -s "-screen 0 ${size}x24" "${run[@]}")
while :; do
  for slot in 0 1; do
    exec 9>"/tmp/ql-render.$slot.lock"
    if flock -n 9; then
      # 9>&-: only this script holds the slot. A child that outlives it must not keep it.
      QL_RENDER=$$ timeout -k 5 "${LIMIT:-170}" "${run[@]}" 2>&1 9>&- | grep -vE "^$|Godot Engine|^Vulkan|leaked at exit|at: cleanup" 9>&-
      status="${PIPESTATUS[0]}"
      # When xvfb-run is killed, its display stays. Stop ours, known by the mark that it inherited.
      for p in $(pgrep -x Xvfb 2>/dev/null); do
        grep -qxz "QL_RENDER=$$" "/proc/$p/environ" 2>/dev/null && kill "$p"
      done
      exit "$status"
    fi
  done
  sleep 0.5
done
