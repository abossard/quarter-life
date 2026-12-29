#!/usr/bin/env bash
# Downloads the Rocketbox files that the build reads (about 2.6 GB of TGA and FBX) at a fixed commit, and checks them.
#   tools/characters/fetch.sh DIR [PATTERN]
# files.sha256 lists them; after a change to cast.txt or clips.txt it needs the new ones.
set -euo pipefail
list="$(cd "$(dirname "$0")" && pwd)/files.sha256"; mkdir -p "${1:?where to}"; cd "$1"
base="https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9"
grep -- "${2:-}" "$list" | while read -r sum file; do
  [ -s "$file" ] || curl -sSf --create-dirs --retry 6 --retry-delay 4 -m 300 -o "$file" "$base/$file" </dev/null
  echo "$sum  $file" | sha256sum --quiet -c - || { rm -f "$file"; exit 1; }
done
