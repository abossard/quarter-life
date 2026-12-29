# Finds Godot. Set GODOT to use your own build of 4.8.
if [ -z "${GODOT:-}" ]; then
  case "$(uname -s)" in
    Darwin) GODOT="$HOME/.cache/quarterlife/godot/4.8-stable/Godot.app/Contents/MacOS/Godot" ;;
    *) GODOT="$HOME/.cache/quarterlife/godot/4.8-stable/godot" ;;
  esac
  [ -x "$GODOT" ] || GODOT="$(command -v godot || true)"
fi
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# macOS has no timeout of its own.
if ! command -v timeout >/dev/null; then
  timeout() { [ "$1" = -k ] && shift 2; perl -e 'alarm shift; exec @ARGV' "$@"; }
fi
