#!/usr/bin/env bash
# Imports assets, loads every script and scene, runs the Godot tests. Go tests: go test ./...
set -u
. "$(dirname "$0")/env.sh"
timeout "${LIMIT:-160}" "$GODOT" --headless --path "$ROOT/game" --import 2>&1 | grep -E "ERROR|SCRIPT|Parse" | head -40
timeout "${LIMIT:-160}" "$GODOT" --headless --path "$ROOT/game" --script res://dev/check.gd 2>&1 | grep -vE "^$|Godot Engine|leaked at exit|at: cleanup"
exit "${PIPESTATUS[0]}"
