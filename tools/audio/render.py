"""Renders the sounds of the game: python render.py [id ...]

Without ids it renders all of them. The result depends only on the recipes: the same code gives the same sound.
Writes game/audio/sounds/*.ogg, game/audio/sounds.json (what sfx.gd reads) and game/audio/SOUNDS.md.
Needs numpy and ffmpeg."""
import os

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")

import glob
import json
import sys
import time
from multiprocessing import Pool

import numpy as np

import dsp
import ogg
from registry import ALL, KINDS

# Each of these registers its recipes; the order is the order of SOUNDS.md.
import feet, doors, phones, desk, machines, elements, bells, creatures, keeper, beds, score  # noqa: E401,E402,F401

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
AUDIO = os.path.join(ROOT, "game/audio")
CEILING = 10 ** (-1.5 / 20)
QUALITY = {"hum": 6.0, "bed": 3.0, "stem": 4.0}
ANYWHERE = ("hum", "engine")  # loops without a beginning: the game may start them at any point, the renderer may turn them
SQUASH = 5.0  # dB of peak limiting that a one-shot may take before it is turned down instead
QUIET_START = -40.0  # dB under the peak that the first sample of an encoded one-shot may reach


def names(s):
    return [s.id] if s.count == 1 else ["%s_%d" % (s.id, i + 1) for i in range(s.count)]


def target(s):
    return s.loud if s.loud is not None else KINDS[s.kind][0]


def level(s):
    return s.level if s.level is not None else KINDS[s.kind][3]


def finish(s, x):
    """The same end for every sound: no DC, no click at either end, the loudness of its kind, no peak over the ceiling."""
    x = dsp.apply(np.atleast_2d(x), dsp.hp(22), wrap=s.loop)
    if not s.loop:
        a = np.abs(x).max(0)
        loud = np.flatnonzero(a > a.max() * 10 ** (-62 / 20))
        first, last = max(0, loud[0] - 30), min(x.shape[-1], loud[-1] + dsp.samples(0.02))
        x = dsp.fades(x[:, first:last], 0.0006, min(0.04, (last - first) / dsp.SR * 0.25))
        x = np.pad(x, ((0, 0), (64, dsp.samples(0.012))))  # room for what the codec smears past the ends
    window = KINDS[s.kind][1]
    most, whole = dsp.loudness(x, window)
    x = x * 10 ** ((target(s) - (whole if s.loop else most)) / 20)
    top = dsp.true_peak(x)
    if top > CEILING:
        if 20 * np.log10(top / CEILING) > SQUASH and not s.loop:
            x *= CEILING * 10 ** (SQUASH / 20) / top
        x = dsp.limit(x, CEILING * 0.97)
        x *= min(1.0, CEILING / dsp.true_peak(x))
    return x


def one(job):
    id, i = job
    s = ALL[id]
    t = time.time()
    name = names(s)[i]
    x = s.make(dsp.rng("%s/%d" % (id, i)), i)
    if s.kind == "door":
        x = dsp.aired(x, dsp.rng("keep"))
    x = finish(s, x)
    path = os.path.join(AUDIO, "sounds", name + ".ogg")
    quality = s.quality if s.quality is not None else QUALITY.get(s.kind, 4.5)
    if s.loop:
        ogg.write_loop(path, x, quality, turn=s.kind in ANYWHERE + ("bed",))
    else:
        # A sharp attack is smeared by the codec to the front. If that reaches the first sample, it needs more room.
        for room in (0, 96, 192, 288):
            y = np.pad(x, ((0, 0), (room, 0)))
            ogg.write(path, y, quality)
            if np.abs(ogg.read(path)[:, 0]).max() < np.abs(x).max() * 10 ** (QUIET_START / 20):
                break
    return name, x.shape, time.time() - t


def catalog():
    out = {}
    for s in ALL.values():
        kind = KINDS[s.kind]
        paths = [os.path.join(AUDIO, "sounds", n + ".ogg") for n in names(s)]
        if not all(os.path.exists(p) for p in paths):
            continue
        n = max(ogg.frames(p) for p in paths) - (ogg.LEAD if s.loop else 0)
        out[s.id] = {"files": names(s), "loop": s.loop, "db": level(s), "bus": kind[2], "far": kind[4], "pitch": kind[5], "vary": kind[6], "seconds": round(n / dsp.SR, 3), "any": s.kind in ANYWHERE}
    return out


INTRODUCTION = """## Calls

| Call | What it does |
| --- | --- |
| `Sfx.play(id, dB)` | in the head: the screen, your own hands |
| `Sfx.play_at(id, node, dB, loop)` | in the world; follows the node, fades when the node goes |
| `Sfx.play_loop(id, node, dB, offset)` | a loop at a point in the space of the node, until `Sfx.stop(player, fade)` |
| `Sfx.step(surface, strength)` | your own step; `Sfx.footstep(surface, node, strength)` is somebody else's. Takes surfaces and `Mats` ids |
| `Sfx.speak_at(stream, node, style)` | `face`, `phone_far` or `pa` |
| `Sfx.announce(stream, text)` | chime, then the words one by one through the whole keep. Queues. Can be awaited |
| `Sfx.set_room(theme, size)` | echo, bed of air and far sounds of a place: a theme, `gallery`, `forecourt`, `guard_room`, `office` |
| `Sfx.set_mood(tension)` | which stems of the score one hears, 0 to 1 |

The level in the lists is added to the dB that you pass. Variations are picked at random, never the same one twice in a row.
"near" is gone at 18 m, "mid" at 34 m, "far" at 60 m. A wall in between takes 11 dB and the treble.

## What plays without a call

`cues.gd` listens to `Bus` and looks at the rooms and desks of the `Level`, so do not play these again:

- the loading screen (`build_loop`, `build_done`, `title_sting`), and the score nine seconds after the keep is ready
- the place where you are: it calls `set_room` itself, on `Bus.room_entered` and `room_left`
- your steps and landings, from the signals of the node in the group `player`
- people: typing while `working`, a snore or a quiet breath while asleep, `success`, `attention`, `alarm_error` and
  `machine_stop` when their state changes to done, needs_input, errored and limit_reached
- the big piece of each room: hearth, glass columns, core, clock, radios, forge, orrery, water
- `room_fanfare` when a new room opens; `room_change`, `prop_place`, `prop_remove` and `relay` when a look changes
- `ui_focus`, `ui_toast`, `ui_deny` for an error toast, `crt_on` and `crt_off` for the terminal, `ui_open` and `ui_close` for build mode

## Buses

Master (limiter at -1 dB) takes Music, Ambience, World (echo of the room), UI (dry) and Speech. Far (distant sounds in the
halls) goes to Ambience. Voice, Phone (330 to 3300 Hz), PA (horn, slap echo) and Announcer (long hall) go to Speech.
Music steps back 9 dB and Ambience 4 dB under Speech. Mic feeds only the recorder: it is muted, and `sfx.gd` keeps it so.
"""


def document(cat):
    size = sum(os.path.getsize(p) for p in glob.glob(os.path.join(AUDIO, "sounds/*.ogg")))
    lines = ["# Sounds", "", "Written by `tools/audio/render.py`; do not edit. Every sound is synthesised by the recipes in `tools/audio`.", "",
             "%d ids, %d files, %.1f MB." % (len(cat), sum(len(c["files"]) for c in cat.values()), size / 1e6), "",
             INTRODUCTION]
    last = ""
    for s in ALL.values():
        if s.id not in cat:
            continue
        if s.group != last:
            last = s.group
            lines += ["", "## " + last, "", "| id | what it is for | files | length | loop | bus | level | carries |", "| --- | --- | --- | --- | --- | --- | --- | --- |"]
        c = cat[s.id]
        lines.append("| `%s` | %s | %d | %.1f s | %s | %s | %+.0f dB | %s |" % (s.id, s.use, len(c["files"]), c["seconds"], "yes" if s.loop else "", c["bus"], c["db"], c["far"] or "in the head"))
    return "\n".join(lines) + "\n"


def main():
    want = sys.argv[1:] or list(ALL)
    os.makedirs(os.path.join(AUDIO, "sounds"), exist_ok=True)
    jobs = [(id, i) for id in want for i in range(ALL[id].count)]
    jobs.sort(key=lambda j: -(ALL[j[0]].kind in ("stem", "bed")))
    with Pool(int(os.environ.get("JOBS", "2"))) as pool:
        for name, shape, took in pool.imap_unordered(one, jobs):
            print("%-24s %6.2f s  %d ch  took %.1f s" % (name, shape[-1] / dsp.SR, shape[0], took), flush=True)
    known = {n for s in ALL.values() for n in names(s)}
    for p in glob.glob(os.path.join(AUDIO, "sounds/*.ogg")):
        if os.path.basename(p)[:-4] not in known:
            os.remove(p)
            if os.path.exists(p + ".import"):
                os.remove(p + ".import")
    cat = catalog()
    with open(os.path.join(AUDIO, "sounds.json"), "w") as f:
        json.dump(cat, f, indent=1)
        f.write("\n")
    with open(os.path.join(AUDIO, "SOUNDS.md"), "w") as f:
        f.write(document(cat))


if __name__ == "__main__":
    main()
