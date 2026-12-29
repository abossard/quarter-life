# Finds Godot, where quarterlife finds it too. Set GODOT to use your own build of 4.8.
if [ -z "${GODOT:-}" ]; then
  cache="${XDG_CACHE_HOME:-$HOME/.cache}/quarterlife/godot/4.8-stable"
  case "$(uname -s)" in
    Darwin) places=("$cache/Godot.app/Contents/MacOS/Godot" /Applications/Godot.app/Contents/MacOS/Godot) ;;
    *) places=("$cache/godot") ;;
  esac
  for GODOT in "${places[@]}" "$(command -v godot || true)"; do [ -x "$GODOT" ] && break; done
fi
if ! command -v "$GODOT" >/dev/null; then
  echo "There is no Godot 4.8 here. Start bin/quarterlife demo once, which downloads it, or set GODOT." >&2
  exit 1
fi
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# macOS has no timeout of its own.
if ! command -v timeout >/dev/null; then
  timeout() { [ "$1" = -k ] && shift 2; perl -e 'alarm shift; exec @ARGV; exit 127' "$@"; }
fi
