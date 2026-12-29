#!/usr/bin/env bash
# Records what the game puts out: listen_in.sh <scene> <out.wav> [--voice0=a.wav --text0="..." --voice1=b.wav --text1="..."]
# Scenes: see game/audio/dev/mix.gd. The marks land in <out.json>. Needs xvfb-run on a machine without a screen, and ffmpeg.
set -eu
. "$(dirname "$0")/../env.sh"
scene=$1
out=$2
shift 2
run=()
[ -n "${DISPLAY:-}" ] || run=(xvfb-run -a -s "-screen 0 64x64x24")
timeout "${LIMIT:-170}" "${run[@]}" "$GODOT" --path "$ROOT/game" --rendering-driver opengl3 --rendering-method gl_compatibility \
  --resolution 64x64 --write-movie "${out%.wav}.avi" --fixed-fps 30 --disable-vsync res://audio/dev/mix.tscn -- \
  "--mix=$scene" "--log=${out%.wav}.json" "$@" 2>&1 | grep -E "ERROR|WARNING|   at:" || true
ffmpeg -v error -y -i "${out%.wav}.avi" -vn -c:a pcm_f32le "$out"
rm "${out%.wav}.avi"
