#!/usr/bin/env bash
# Shoots the films of the readme: the game plays its own tape, frame by frame, with the sound that belongs to it.
#   tools/film.sh                 all scenes, and the showcase that joins them
#   tools/film.sh call talk       only these
#   tools/film.sh -v              first: has every line spoken that the scenes ask for (needs Go and the voices of quarterlife)
#   tools/film.sh -j              joins again what was shot before
#   tools/film.sh -l [call talk]  only says which scenes there are
# From the environment: SIZE=1280x720, FPS=24, QUALITY=low|medium|high, SCALE=0.67 (of the 3D picture, sharpened with FSR),
# RENDERER=gl_compatibility for the light one: no mist and softer shadows, but quick, and enough with 3 GB of memory.
# OUT=films, RAW=1 keeps the pictures for another cut, LIMIT=seconds for one scene.
# It needs ffmpeg with x264 and webp. On a Mac: brew install ffmpeg. With a GPU a scene takes about as long as it lasts, or less;
# without one it takes seconds for each frame, and 7 GB of memory.
set -u
SCENES="arrival hall call talk approve rooms restyle people desks end"
if [ "${1:-}" = -l ]; then shift; for s in ${*:-$SCENES}; do case " $SCENES " in *" $s "*) echo "$s" ;; *) echo "There is no scene $s." >&2 ;; esac; done; exit; fi
. "$(dirname "$0")/env.sh"
size="${SIZE:-1280x720}"; fps="${FPS:-24}"; quality="${QUALITY:-high}"; scale="${SCALE:-1}"; fade=0.4; MOST=9900000
# Godot writes JPEG pictures, with other colours than films have. Not every player looks which ones it gets.
colours=(-pix_fmt yuv420p -color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709)
exact=accurate_rnd+full_chroma_int; rgb="scale=flags=$exact,format=bgra"      # webp has its own colours, and makes them out of RGB
mkdir -p "${OUT:-$ROOT/films}/raw" && out="$(cd "${OUT:-$ROOT/films}" && pwd)"
voices="$ROOT/game/dev/film/voices/index.json"
linux=; [ "$(uname -s)" = Linux ] && linux=1
join=; speak=
case "${1:-}" in -j) join=1; shift ;; -v) speak=1; shift ;; esac
command -v ffmpeg >/dev/null || { echo "ffmpeg is missing. On a Mac: brew install ffmpeg" >&2; exit 1; }
webp=; ffmpeg -hide_banner -encoders 2>/dev/null | grep -q libwebp && webp=1
[ -n "$webp" ] || echo "This ffmpeg cannot write webp, so there will be no posters and animations (Homebrew: ffmpeg-full)." >&2
ff() { ffmpeg -nostdin -hide_banner -loglevel error -y "$@"; }

machine_mb() { awk '/MemAvailable/ {print int($2 / 1024)}' /proc/meminfo; }

# What the container can still have. It often gets less than the machine, and kills without a word.
group_mb() {
  local own=/sys/fs/cgroup/memory group
  group="$own$(sed -n 's/^[0-9]*:memory://p' /proc/self/cgroup)"
  [ -r "$group/memory.limit_in_bytes" ] || group=$own
  if [ ! -r "$group/memory.limit_in_bytes" ]; then machine_mb; return; fi
  awk -v limit="$(cat "$group/memory.limit_in_bytes")" -v used="$(cat "$group/memory.usage_in_bytes")" \
    '/^total_(in)?active_file/ {used -= $2} END {printf "%d", (limit - used) / 1048576}' "$group/memory.stat"
}

free_mb() { local a b; a=$(machine_mb); b=$(group_mb); [ "$b" -lt "$a" ] && a=$b; echo "$a"; }

# The Godot of this script, known by the mark that it inherited.
mine() { for p in $(pgrep -x "$1" 2>/dev/null); do grep -qxz "QL_RENDER=$$" "/proc/$p/environ" 2>/dev/null && echo "$p"; done; }

# Runs a command in one of the slots that this machine has for pictures (SLOTS names others than the two of shot.sh), and stops it before the memory is gone.
in_slot() {
  if [ -z "$linux" ] || [ -n "${CI:-}" ]; then "$@"; return; fi   # nobody else is there
  while :; do
    for slot in ${SLOTS:-0 1}; do
      exec 9>"/tmp/ql-render.$slot.lock"
      if flock -n 9; then
        if [ "$(free_mb)" -lt "${NEEDS_MB:-7000}" ]; then exec 9>&-; break; fi
        QL_RENDER=$$ "$@" 9>&- &
        local run=$!
        while kill -0 $run 2>/dev/null; do
          # First it holds its breath, because most of the time somebody else is done soon.
          local left; left=$(group_mb)
          if [ "$(machine_mb)" -lt 1300 ] || [ "$left" -lt 300 ]; then
            echo "The memory is nearly used up: I stop." >&2; kill -CONT $(mine godot) 2>/dev/null; kill $(mine godot) 2>/dev/null
          elif [ "$left" -lt 700 ]; then kill -STOP $(mine godot) 2>/dev/null
          elif [ "$left" -gt 1000 ]; then kill -CONT $(mine godot) 2>/dev/null; fi
          sleep 1
        done
        wait $run; local status=$?
        for p in $(mine Xvfb); do kill "$p"; done
        exec 9>&-
        return $status
      fi
    done
    sleep 0.4
  done
}

# The settings of whoever films have no part in it.
own_home() { mkdir -p "$out/raw/home"; HOME="$out/raw/home" XDG_DATA_HOME="$out/raw/home/data" XDG_CONFIG_HOME="$out/raw/home/config" "$@"; }

# One run may be stopped because others need the memory. What it has drawn until then is kept, and the next run goes on there:
# everything in a film follows the game's clock, so it does the same again, and only the drawing takes time.
shoot() {
  local s=$1 raw="$out/raw/$1.avi" log="$out/raw/$1.log" run from="" to="" got=0 have try cuts=() pieces=() k
  rm -f "$out/raw/$s".piece*.avi
  echo "$s: shooting"
  for try in $(seq 1 "${TRIES:-8}"); do
    run=(timeout -k 5 "${LIMIT:-14400}" "$GODOT" --path "${GAME:-$ROOT/game}" ${RENDERER:+--rendering-method "$RENDERER"} --write-movie "$raw" --fixed-fps "$fps" --resolution "$size" res://dev/film/film.tscn --
      "--scene=$s" --patience=900 "--missing=$out/raw/missing.jsonl" --fixture=res://dev/fixtures/show.json "--size=$size" "--quality=$quality" "--scale=$scale" "--skip=$got" ${ARGS:-})
    [ -n "$linux" ] && [ -z "${DISPLAY:-}" ] && run=(xvfb-run -a -s "-screen 0 ${size}x24" "${run[@]}")
    own_home in_slot "${run[@]}" >"$log" 2>&1
    from=$(mark "$log" start); to=$(mark "$log" end)
    [ -n "$from" ] && [ -n "$to" ] && [ "$to" -gt "$from" ] && break
    grep -q "nearly used up\|Killed" "$log" || break
    [ -n "$from" ] || continue
    have=$(ffprobe -v error -select_streams v -count_packets -show_entries stream=nb_read_packets -of csv=p=0 "$raw" 2>/dev/null | tr -dc 0-9)
    have=$(( ${have:-0} - from - 2 ))
    if [ "$have" -gt $((got + 4)) ]; then
      k=${#pieces[@]}; mv "$raw" "$out/raw/$s.piece$k.avi"
      pieces+=("$out/raw/$s.piece$k.avi"); cuts+=("$((from + got)):$((from + have))"); got=$have
      echo "$s: stopped after $got frames, goes on there"
    fi
  done
  if [ -z "$from" ] || [ -z "$to" ] || [ "$to" -le "$from" ]; then
    echo "$s: no film. The last lines of $log:" >&2; grep -v '^$' "$log" | tail -5 >&2; rm -f "$raw" "$out/raw/$s".piece*.avi; return 1
  fi
  grep -E "SCRIPT ERROR|^FILM .*vain|no recording" "$log" | sort | uniq -c >&2
  # Cut out what belongs to the film. Hardly any loss, and picture and sound of the same length. The sound is all from the last run.
  pieces+=("$raw"); cuts+=("$((from + got)):$to")
  local long inputs=() graph="" list=""; long=$(calc "($to - $from) / $fps")
  for k in $(seq 0 $((${#pieces[@]} - 1))); do
    inputs+=(-i "${pieces[$k]}")
    graph="$graph[$k:v]trim=start_frame=${cuts[$k]%:*}:end_frame=${cuts[$k]#*:},setpts=PTS-STARTPTS,scale=${size/x/:}:in_range=full:out_range=limited:out_color_matrix=bt709:flags=bicubic+$exact,format=yuv420p[v$k];"; list="$list[v$k]"
  done
  graph="$graph$list concat=n=${#pieces[@]}:v=1:a=0[v];[$k:a]atrim=start=$(calc "$from / $fps"),asetpts=PTS-STARTPTS,apad,atrim=duration=$long[a]"
  ff "${inputs[@]}" -filter_complex "$graph" -map "[v]" -map "[a]" -r "$fps" -c:v libx264 -preset veryfast -crf 10 "${colours[@]}" -c:a pcm_s16le "$out/raw/$s.mkv" || return 1
  { echo "seconds=$long"; echo "poster=$(calc "($(mark "$log" poster "$(( (from + to) / 2 ))") - $from) / $fps")"; echo "loop=$(calc "($(mark "$log" loop "$from") - $from) / $fps")"; } >"$out/raw/$s.txt"
  [ -n "${RAW:-}" ] || rm -f "$raw" "$out/raw/$s".piece*.avi
}

calc() { awk "BEGIN {printf \"%.4f\", $1}"; }
# The frame that the studio noted for something, or $3.
mark() { local n; n=$(sed -n "s/^FILM $2 \([0-9]*\).*/\1/p" "$1" | head -1); echo "${n:-${3:-}}"; }
value() { sed -n "s/^$2=//p" "$out/raw/$1.txt"; }

# Loudness for the web, with one gain for the whole film: what is quiet in the game stays quiet.
loud() {
  local m; m=$(ffmpeg -nostdin -hide_banner -i "$1" -map 0:a -af loudnorm=I=-16:TP=-2.5:LRA=20:print_format=json -f null - 2>&1)
  local f="loudnorm=I=-16:TP=-2.5:LRA=20:linear=true" k v
  for k in input_i:measured_I input_tp:measured_TP input_lra:measured_LRA input_thresh:measured_thresh target_offset:offset; do
    v=$(printf '%s\n' "$m" | sed -n "s/.*\"${k%%:*}\" : \"\([-0-9.]*\)\".*/\1/p"); [ -n "$v" ] && f="$f:${k##*:}=$v"
  done
  echo "$f,aresample=48000"
}

size_of() { wc -c <"$1" | tr -d ' '; }

finish() {   # $1: with all pictures and sounds, $2: the name of the film
  local sound; sound=$(loud "$1")
  ff -i "$1" -c:v libx264 -preset slow -crf "${CRF:-25}" -profile:v high "${colours[@]}" -af "$sound" -c:a aac -b:a 128k -movflags +faststart "$out/$2.mp4" || return 1
  rm -f "$out/$2.small.mp4"
  [ "$(size_of "$out/$2.mp4")" -gt "$MOST" ] || return 0
  # GitHub shows a film in a page only up to 10 MB. So there is another one that uses these as well as it can, in two passes.
  local long rate high=""; long=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$1")
  rate=$(calc "int(($MOST * 0.98 * 8 / $long - 100000) / 1000)"); rate=${rate%.*}
  [ "$rate" -ge 900 ] || high="scale=-2:540:flags=lanczos,"
  local as=(-vf "fps=$fps,${high}format=yuv420p" "${colours[@]}" -c:v libx264 -preset slow -b:v "${rate}k" -profile:v high -passlogfile "$out/raw/$2.pass")
  ff -i "$1" "${as[@]}" -pass 1 -an -f mp4 /dev/null && ff -i "$1" "${as[@]}" -pass 2 -af "$sound" -c:a aac -b:a 96k -movflags +faststart "$out/$2.small.mp4"
  rm -f "$out/raw/$2.pass"*
}

pictures() {   # $1: name, $2: second of the poster, $3: second where the animation begins, $4: how long it is
  [ -n "$webp" ] || return 0
  ff -ss "$2" -i "$out/raw/$1.mkv" -frames:v 1 -vf "$rgb" -c:v libwebp -q:v 82 "$out/$1.webp"
  loop_of "$1" -ss "$3" -t "$4" -i "$out/raw/$1.mkv"
}

# A short silent animation. $1: name, then what ffmpeg reads. When it is too large it gets smaller, but never worse: below this
# quality the format leaves parts of the old picture in dark places. The noise of the picture goes for the same reason.
loop_of() {
  local name="$1" w; shift
  for w in 640 600 560 520 480 440 400; do
    ff "$@" -an -vf "fps=10,scale=$w:-2:flags=lanczos,hqdn3d=1.5:1.5:4:4,$rgb" -c:v libwebp_anim -loop 0 -quality 80 -compression_level 4 "$out/$name.loop.webp"
    [ "$(size_of "$out/$name.loop.webp")" -le 2900000 ] && break
  done
}

# The animation of the showcase: a second out of every scene.
teaser() {
  local inputs=() v="" n=0 s
  for s in $SCENES; do
    [ -f "$out/raw/$s.mkv" ] || continue
    inputs+=(-ss "$(calc "$(value "$s" poster) - 0.3")" -t 1.1 -i "$out/raw/$s.mkv"); v="$v[$n:v]"; n=$((n + 1))
  done
  ff "${inputs[@]}" -filter_complex "${v}concat=n=$n:v=1:a=0" -c:v libx264 -preset veryfast -crf 12 "${colours[@]}" "$out/raw/teaser.mkv" && loop_of showcase -i "$out/raw/teaser.mkv"
  rm -f "$out/raw/teaser.mkv"
}

cut_scene() {
  finish "$out/raw/$1.mkv" "$1" && pictures "$1" "$(value "$1" poster)" "$(value "$1" loop)" "${LOOP:-5}"
  echo "$1: $(value "$1" seconds) s, $(size_of "$out/$1.mp4") bytes"
}

# One film of all scenes that there are, in the order of the story.
join_all() {
  local inputs=() graph="" v="" a="" at=0 n=0 s
  for s in $SCENES; do
    [ -f "$out/raw/$s.mkv" ] || { echo "The showcase lacks $s." >&2; continue; }
    inputs+=(-i "$out/raw/$s.mkv")
    graph="$graph[$n:v]settb=AVTB,fps=$fps,format=yuv420p[v$n];"
    if [ $n = 0 ]; then v="v0"; a="0:a"; at=$(value "$s" seconds)
    else
      at=$(calc "$at - $fade")
      graph="$graph[$v][v$n]xfade=transition=fade:duration=$fade:offset=$at[x$n];[$a][$n:a]acrossfade=d=$fade[y$n];"
      v="x$n"; a="y$n"; at=$(calc "$at + $(value "$s" seconds)")
    fi
    n=$((n + 1))
  done
  [ $n -gt 1 ] || return 0
  ff "${inputs[@]}" -filter_complex "${graph%;}" -map "[$v]" -map "[$a]" -c:v libx264 -preset veryfast -crf 12 "${colours[@]}" -c:a pcm_s16le "$out/raw/showcase.mkv" || return 1
  finish "$out/raw/showcase.mkv" showcase
  [ -z "$webp" ] || { ff -ss "$(calc "$at - 1.5")" -i "$out/raw/showcase.mkv" -frames:v 1 -vf "$rgb" -c:v libwebp -q:v 82 "$out/showcase.webp"; teaser; }
  rm -f "$out/raw/showcase.mkv"
  echo "showcase: $at s, $(size_of "$out/showcase.mp4") bytes, small $(size_of "$out/showcase.small.mp4" 2>/dev/null)"
}

# The evening of the demo is no scene. Its lines stand in the script that writes it.
speak_evening() {
  rm -f "$out/raw/evening.jsonl"
  python3 "$ROOT/tools/film/make_show.py" --lines "$out/raw/evening.jsonl" && (cd "$ROOT" && go run ./tools/film/voices -check "$out/raw/evening.jsonl") && echo "Every line has its voice."
}

# Plays the scenes without pictures. A line without a recording goes to a file, and then somebody speaks it. A spoken line has
# another length than the babble in its place, so that others may be asked for: once more, until nothing is missing.
speak_all() {
  local list="$out/raw/missing.jsonl" round s
  for round in 1 2 3 4; do
    rm -f "$list"
    for s in ${*:-$SCENES}; do
      own_home timeout 300 "$GODOT" --headless --path "$ROOT/game" --fixed-fps "$fps" res://dev/film/film.tscn -- "--scene=$s" --fixture=res://dev/fixtures/show.json --quality=low "--missing=$list" >"$out/raw/$s.voices.log" 2>&1
      grep -E "SCRIPT ERROR|^FILM .*vain" "$out/raw/$s.voices.log" >&2
    done
    [ -f "$list" ] || { speak_evening; return; }
    (cd "$ROOT" && go run ./tools/film/voices -check "$list") || return 1
  done
  echo "After $round rounds there are still lines without a voice: $list" >&2
  return 1
}

failed=0
[ -z "$speak" ] || { speak_all "$@"; exit; }
if [ -z "$join" ]; then
  [ -f "$voices" ] || { echo "Nobody has spoken the lines yet. Run tools/film.sh -v first." >&2; exit 1; }
  for s in ${*:-$SCENES}; do shoot "$s" && cut_scene "$s" || failed=1; done
fi
[ -n "$join" ] || [ $# = 0 ] && join_all
exit $failed
