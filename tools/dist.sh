#!/usr/bin/env bash
# Puts everything that Quarter-Life needs into one folder: the program, the libraries of the voices and the game.
#   tools/dist.sh [FOLDER]        a new folder, dist/quarterlife without one
# "go build" is enough to run it from here. Such a program finds its voice libraries only in Go's module cache, so a copy
# of it alone does not start on another machine, or after "go clean -modcache". This folder can be moved and copied.
set -euo pipefail
to="${1:-}"
case "$to" in ''|/*) ;; *) to="$PWD/$to" ;; esac # It is meant from where the person stands.
cd "$(dirname "$0")/.."
to="${to:-$PWD/dist/quarterlife}"
[ ! -e "$to" ] || { echo "$to is there already." >&2; exit 1; }
case "$(go env GOOS)" in
  darwin) system=macos; libs='libsherpa-onnx-c-api.dylib libonnxruntime.[0-9]*.dylib'; here=@loader_path ;;
  linux) system=linux; libs='libsherpa-onnx-c-api.so libonnxruntime.so'; here='$ORIGIN' ;;
  *) echo "This works on macOS and Linux." >&2; exit 1 ;;
esac
case "$(go env GOARCH)" in amd64) cpu=x86_64 ;; arm64) cpu=aarch64 ;; *) cpu=none ;; esac
mkdir -p "$to"
go build -trimpath -ldflags "-r $here" -o "$to/quarterlife" ./cmd/quarterlife
from="$(go list -m -f '{{.Dir}}' "github.com/k2-fsa/sherpa-onnx-go-$system")/lib"
for lib in $libs; do
  install -m 644 "$from/$cpu"-*/$lib "$to/"
done
git ls-files -z game | tar --null -T - -cf - | tar -xf - -C "$to"
cp LICENSE NOTICE.md README.md "$to/"
cp -R licences "$to/"
echo "$to is complete. Start $to/quarterlife."
echo "The voices in it contain espeak-ng: pass this folder on only under the terms of the GPL-3.0, see NOTICE.md."
