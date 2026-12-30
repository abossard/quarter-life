#!/usr/bin/env bash
# Makes the web pack, the game for a browser: tools/web.sh [DIR] (build/web when there is none).
# The first time takes minutes, because every picture is made smaller. Try the demo with any web server, for example: python3 -m http.server -d build/web
# GODOT names an engine of your own, FIXTURE another recorded evening, PROGRAMS what tools/web/visit.js wrote down for a faster opening.
set -e
cd "$(dirname "$0")/.."
out="${1:-build/web}"
mkdir -p "$out"
exec go run ./tools/webpack -version "$(git describe --always --dirty 2>/dev/null || echo dev)" ${FIXTURE:+-fixture "$FIXTURE"} ${PROGRAMS:+-programs "$PROGRAMS"} "$out"
