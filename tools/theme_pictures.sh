#!/usr/bin/env bash
# Takes the pictures of the eight room themes that build mode shows, and packs them into game/studio/assets/themes.
#   tools/theme_pictures.sh                  all of them (some minutes each without a GPU)
#   tools/theme_pictures.sh archive foundry  only these
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
out="$here/../game/studio/assets/themes"
raw="$(mktemp -d)"
trap 'rm -rf "$raw"' EXIT
[ $# -gt 0 ] || set -- great_hall alchemy_lab reactor_crypt archive signals_room foundry observatory glasshouse
# One at a time: a room with everything in it takes three gigabytes.
for theme in "$@"; do
  SIZE="${SIZE:-1024x576}" LIMIT="${LIMIT:-600}" "$here/shot.sh" res://studio/dev/theme_pictures.gd "$raw" "--only=$theme" || true
  ffmpeg -loglevel error -y -i "$raw/$theme.png" -vf scale=896:504:flags=lanczos -c:v libwebp -quality 82 "$out/$theme.webp"
done
ls -la "$out"
