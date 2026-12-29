"""The score: 48 bars at 72 beats a minute in D minor, in four stems that lock together.

pads: strings and a drone, always there. pulse: a plucked bass, a heart and a clock. bells: the motif of the keep, D A Bb F,
turned to fit each chord. tense: tremolo strings that rub, low brass, drums, bowed metal. Sfx.set_mood mixes them."""
from bells import boom, brass, tubular, vibe
from dsp import *
from registry import group, sound

group("Music")

N = 6890 * 1024      # a whole number of codec blocks, so that all four stems keep exactly this length
BEAT = N / SR / 192
BAR4 = 16 * BEAT     # every chord lasts four bars

# Low to high; the voices move by steps where they can.
CHORDS = (
    (38, 45, 53, 57, 64),  # D minor with the ninth
    (34, 41, 50, 57, 65),  # B flat, major seventh
    (31, 38, 50, 58, 65),  # G minor seventh
    (33, 40, 50, 55, 64),  # A, suspended: it wants to go home
    (38, 45, 53, 57, 62),  # home
    (36, 43, 52, 55, 62),  # C with the ninth: a window opens
    (34, 41, 50, 57, 60),  # B flat again, from above
    (39, 46, 55, 58, 62),  # E flat: the stranger in the key
    (31, 43, 50, 58, 64),  # G minor sixth
    (33, 50, 53, 57, 65),  # D minor over A
    (33, 52, 55, 58, 61),  # A with the flat ninth: the darkest place
    (38, 45, 50, 55, 62),  # D, without a third: a question
)


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def hall(x, r, t60, wet, bright=0.35, size=(24, 14, 46), low=140):
    """The loop in a big room: the tail of the last bar rings into the first."""
    h = room(r, size, t60, bright, 0.03)
    y = np.stack([conv(x[c], h[c], wrap=True) for c in (0, 1)])
    y = apply(y, hp(low, 1), wrap=True)
    return x + wet * y * np.sqrt((x ** 2).sum() / ((y ** 2).sum() + 1e-12))


def _strings(f, n, r, voices=3, top=3200, tilt=1.15):
    """A desk of players: each a little out of tune, each with a bow that is never quite steady."""
    out = np.zeros((2, n))
    for v in range(voices):
        cents = r.normal(0, 5.0) + (v - (voices - 1) / 2) * 5
        f0 = f * 2 ** (cents / 1200) * (1 + 0.0022 * (drift(n, r, 1.2) - 0.5))
        out += pan(saw(f0, n, r, top, tilt) * (0.75 + 0.25 * drift(n, r, 0.8)), np.clip(r.normal(0, 0.55), -0.95, 0.95))
    return out / voices


@sound("music_pads", "stem", "strings and a drone; always there", loop=True, loud=-24.0, tags=("Music", "Ambient music", "Drone", "Synthesizer", "Scary music", "Soundtrack music"))
def music_pads(r, i):
    x = np.zeros((2, N))
    lap = 3.2
    m = samples(BAR4 + lap)
    for c, chord in enumerate(CHORDS):
        light = (0.45, 0.55, 0.5, 0.65, 0.5, 0.9, 0.75, 1.0, 0.7, 0.55, 0.35, 0.4)[c]
        for v, note in enumerate(chord):
            late = 0.35 * v * r.uniform(0.6, 1.2)  # the voices do not change together
            y = _strings(hz(note), m, r, 3 if v else 2)
            open_ = 260 + 1500 * light * (0.4 + 0.15 * v)
            for ch in (0, 1):
                y[ch] = moving(y[ch], lambda f, t: 1 / np.sqrt(1 + (f / (open_ * (0.55 + 0.45 * np.sin(np.pi * np.clip(t / (BAR4 + lap), 0, 1))))) ** 6))
            add(x, y * swell(m, lap, lap, 1.0), c * BAR4 + late, (1.1, 0.8, 0.62, 0.55, 0.42)[v], True)
    t = np.arange(N) / SR
    turn = lambda f: round(f * N / SR) * SR / N
    for f, w, g in ((36.71, 0, 0.30), (73.42, -0.4, 0.16), (73.60, 0.4, 0.16), (110.1, 0.1, 0.07)):  # the drone under it all
        x += pan(np.sin(TAU * turn(f) * t + r.uniform(0, 6)) * drift(N, r, 0.12, 0.45, 1.0), w) * g
    # A choir of air: the same chord, breathed through noise.
    for ch in (0, 1):
        src = noise(N, r, -2, 150, 7000)
        table = np.array([[hz(c[2] + 12), hz(c[3] + 12), hz(c[4] + 12)] for c in CHORDS])

        def voice(f, s):
            k = (s[:, 0] / BAR4).astype(int) % 12
            e = np.sin(np.pi * ((s / BAR4) % 1.0)) ** 0.8
            return e * sum(resonance(f, table[k, j][:, None], 0.03) for j in range(3))
        y = moving(src, voice, wrap=True, block=4096)
        x[ch] += 0.16 * y / y.std() * x.std()
    x = apply(x, shelf(2500, -3), hp(30), wrap=True)
    return hall(x, r, 4.6, 0.8)


def _pluck(f, r, bright, t60=0.7):
    """A low string that is stopped with the palm."""
    n = samples(1.1)
    x = saw(f, n, r, 2400, 0.9) + 0.6 * np.sin(TAU * f * np.arange(n) / SR)
    x = moving(x, lambda q, s: 1 / np.sqrt(1 + (q / (120 + 1500 * bright * np.exp(-np.maximum(s, 0) / 0.07) + 90)) ** 6), block=512)
    return x * decay(n, t60) * swell(n, 0.004, 0.2)


@sound("music_pulse", "stem", "a plucked bass, a heart, a clock; when something is going on", loop=True, loud=-25.0, tags=("Music", "Drum machine", "Synthesizer", "Heart sounds, heartbeat", "Electronic music", "Throbbing"))
def music_pulse(r, i):
    x = np.zeros((2, N))
    walk = (0, 0, 7, 0, 12, 0, 7, 10)            # above the root, in eighths
    push = (1.0, 0.35, 0.6, 0.45, 0.85, 0.3, 0.7, 0.5)
    for bar in range(48):
        c = bar // 4
        root = CHORDS[c][0]
        root = root + 12 if root < 34 else root
        third = CHORDS[c][2]
        grow = (0.7, 0.8, 0.9, 1.0)[bar % 4]
        for e in range(8):
            if bar % 8 == 7 and e in (1, 3, 5, 6):  # the bass holds its breath before every other chord
                continue
            step = walk[e]
            if step == 10:
                step = (third - root) % 12
            g = push[e] * grow * r.uniform(0.9, 1.05)
            add(x, pan(_pluck(hz(root + step), r, 0.35 + 0.65 * g), 0.18 * (-1) ** e), (bar * 4 + e * 0.5) * BEAT + r.normal(0, 0.003), 0.5 * g, True)
        for at, g in ((0.0, 1.0), (0.36, 0.55)):  # lub, dub
            n = samples(0.5)
            t = np.arange(n) / SR
            beat = np.sin(TAU * (43 * t + 0.9 * (1 - np.exp(-t / 0.018)))) * decay(n, 0.38) * np.clip(t / 0.004, 0, 1)
            add(x, pan(beat, 0), (bar * 4 + at) * BEAT, 1.0 * g * (0.8 if bar % 2 else 1.0), True)
        for s in range(16):  # the clock in the next room
            if s % 4 == 0 or r.uniform() < 0.25:
                continue
            n = samples(0.06)
            tick = apply(r.normal(0, 1, n), bp(2600 if s % 2 else 1900, 5)) * decay(n, 0.045)
            add(x, pan(tick, 0.45 * np.sin(bar + s)), (bar * 4 + s * 0.25) * BEAT + r.normal(0, 0.002), 0.34 * (0.5 if s % 2 else 0.9), True)
    return hall(apply(x, hp(32), wrap=True), r, 1.6, 0.28, 0.4, (10, 6, 16), 220)


# (bar, beat, note, how hard, which bell). "t" a tube, "v" a vibraphone, "m" a musical box.
MELODY = (
    (0, 2, 74, 0.9, "t"), (1, 0, 81, 0.8, "t"), (1, 2, 82, 0.9, "t"), (2, 0, 77, 1.0, "t"),
    (5, 1, 84, 0.4, "v"), (5, 2, 81, 0.5, "v"), (6, 0, 77, 0.6, "v"),
    (9, 0, 82, 0.6, "v"), (9, 1.5, 81, 0.4, "v"), (10, 0, 79, 0.6, "v"), (10, 3, 86, 0.3, "m"), (11, 0, 89, 0.3, "m"),
    (12, 2, 76, 0.8, "t"), (13, 2, 74, 0.7, "t"),
    (16, 0, 86, 0.35, "m"), (16, 1, 93, 0.35, "m"), (16, 2, 94, 0.4, "m"), (16, 3, 89, 0.45, "m"), (17, 2, 86, 0.3, "m"),
    (18, 0, 74, 0.5, "v"), (18, 2, 77, 0.5, "v"),
    (20, 2, 79, 0.8, "v"), (21, 0, 86, 0.7, "v"), (21, 2, 88, 0.8, "v"), (22, 0, 84, 0.9, "v"),
    (25, 0, 82, 0.6, "t"), (25, 2, 81, 0.6, "t"), (26, 2, 77, 0.6, "t"),
    (28, 0, 75, 1.0, "t"), (29, 0, 82, 0.8, "t"), (29, 2, 79, 0.7, "v"), (30, 0, 86, 0.8, "v"), (30, 2, 87, 0.35, "m"), (31, 0, 91, 0.3, "m"),
    (33, 0, 82, 0.5, "v"), (33, 2, 76, 0.6, "v"), (34, 2, 74, 0.5, "v"),
    (36, 2, 74, 0.7, "t"), (37, 0, 81, 0.6, "t"), (37, 2, 82, 0.6, "t"), (38, 2, 77, 0.7, "t"),
    (41, 0, 73, 0.8, "t"), (42, 0, 82, 0.4, "m"), (42, 1, 85, 0.35, "m"), (42, 2, 88, 0.3, "m"),
    (44, 0, 86, 0.3, "m"), (44, 2, 93, 0.3, "m"), (45, 0, 94, 0.3, "m"), (46, 0, 74, 0.7, "t"),
)


@sound("music_bells", "stem", "the motif, with much silence; when all is well", loop=True, loud=-26.0, tags=("Music", "Chime", "Tubular bells", "Vibraphone", "Glockenspiel", "Lullaby"))
def music_bells(r, i):
    x = np.zeros((2, N))
    for bar, beat, note, g, kind in MELODY:
        f = hz(note)
        if kind == "t":
            y = hit(samples(6.0), tubular(r, f, 5.0, 0.72), 0.5, r)
        elif kind == "v":
            n = samples(5.0)
            y = hit(n, vibe(r, f, 4.0), 0.9, r) * (1 + 0.18 * np.sin(TAU * 4.6 * np.arange(n) / SR))
        else:
            y = hit(samples(3.0), [(f, 2.2, 0.8), (f * 2.0, 0.9, 0.12), (f * 5.9, 0.35, 0.12), (f * 1.002, 2.2, 0.25)], 0.25, r)
        add(x, pan(y * swell(len(y), 0.0005, 1.0), 0.6 * np.sin(note * 1.7)), (bar * 4 + beat) * BEAT + r.normal(0, 0.008), g, True)
    # An echo of three eighths, darker each time.
    echo = np.zeros_like(x)
    y = x
    for k in range(3):
        y = apply(np.roll(y[::-1], samples(1.5 * BEAT), axis=-1), lp(2600, 1), wrap=True) * 0.42
        echo += y
    return hall(apply(x + echo, hp(120), wrap=True), r, 5.0, 0.9, 0.5)


@sound("music_tense", "stem", "strings that rub, low brass, drums, bowed metal; when something is wrong", loop=True, loud=-22.0, tags=("Music", "Scary music", "Orchestra", "Drum", "Soundtrack music", "Timpani", "String section"))
def music_tense(r, i):
    x = np.zeros((2, N))
    rub = ((74, 75), (74, 76), (74, 75), (76, 77), (74, 75), (74, 76), (72, 73), (74, 75), (76, 77), (76, 77), (73, 74), (74, 75))
    trem = N / SR / 192 / 6  # six bow strokes to the beat
    for c, chord in enumerate(CHORDS):
        for half in (0, 1):  # two swells to a chord, the second one higher
            m = samples(8 * BEAT + 0.8)
            t = np.arange(m) / SR
            stroke = 0.45 + 0.55 * np.abs(np.sin(np.pi * t / trem + 0.25 * drift(m, r, 9))) ** 0.7
            env = np.interp(t, [0, 5.2 * BEAT, 7.4 * BEAT, 8 * BEAT, 8 * BEAT + 0.8], [0.12, 0.55, 1.0, 0.6, 0])
            for k, note in enumerate(rub[c]):
                y = _strings(hz(note + 12 * (half if k else 0)), m, r, 3, 7000, 0.95)
                y = apply(y, peak(1100, 5, 1.0), peak(2600, 5, 1.2), hp(320), lp(5200))
                add(x, y * env * stroke, (c * 16 + half * 8) * BEAT, 0.42 * (0.8 if half and k else 1.0), True)
        n = samples(9 * BEAT)
        env = points(n, (0, 0), (0.5, 0.35), (2.6, 1.0), (4.4, 0.55), (9 * BEAT - 0.02, 0))
        for w, step, g in ((-0.5, 0, 1.0), (0.5, 12, 0.8), (0.0, 19 if c not in (7, 10) else 18, 0.5)):
            root = chord[0] + (12 if chord[0] < 33 else 0)
            y = brass(hz(root + step), n, r, 0.42) * env
            y = 0.6 * y + 0.4 * apply(np.tanh(y * 5), lp(1600)) * env  # it rasps when it is pushed
            add(x, pan(y, w), c * 16 * BEAT, 0.55 * g, True)
    drum = {}
    for k, (f, t60, g) in enumerate(((58, 0.75, 1.0), (88, 0.5, 0.7), (118, 0.4, 0.55))):
        n = samples(1.0)
        t = np.arange(n) / SR
        y = np.sin(TAU * (f * t + 0.8 * (1 - np.exp(-t / 0.02)))) * decay(n, t60) + 0.35 * np.sin(TAU * f * 1.59 * t) * decay(n, t60 * 0.5)
        add(y, burst(0.1, r, [(200, 900, -6, 0.0008, 0.05), (900, 3500, -12, 0.0005, 0.03)], 0.5), 0, 0.7)
        drum[k] = y * g
    grid = "0..2.1.0..12.2.1"  # sixteenths
    for bar in range(48):
        for s, ch in enumerate(grid):
            if ch == "." or (bar % 4 == 0 and s > 9):
                continue
            g = (1.0 if s in (0, 7) else 0.6) * (0.75 + 0.25 * (bar % 4) / 3) * r.uniform(0.85, 1.1)
            add(x, pan(drum[int(ch)], (0, -0.45, 0.45)[int(ch)]), (bar * 4 + s * 0.25) * BEAT + r.normal(0, 0.004), 0.75 * g, True)
        if bar % 8 == 7:  # a roll into the next chord
            for s in range(24):
                add(x, pan(drum[1 + s % 2], 0.3 * (-1) ** s), (bar * 4 + 1 + s / 8) * BEAT, 0.10 + 0.024 * s, True)
    for c in range(12):  # bowed metal: long, thin, never in tune
        n = samples(12 * BEAT)
        f = r.uniform(700, 1500)
        src = noise(n, r, -1, 300, 9000) * (0.5 + 0.5 * np.abs(np.sin(TAU * 11 * np.arange(n) / SR + 6 * drift(n, r, 1))))
        y = moving(src, lambda q, s: sum(a * resonance(q, f * k * (1 + 0.02 * np.sin(s * 0.9 + k)), 0.012) for k, a in ((1, 1.0), (1.47, 0.9), (2.09, 0.8), (2.56, 0.6), (3.7, 0.4))), block=4096)
        add(x, pan(y / y.std() * swell(n, 5.5, 5.5), 0.7 * np.cos(np.linspace(0, 3, n) + c)), (c * 16 + 6) * BEAT, 0.05, True)
    return hall(apply(x, hp(30), wrap=True), r, 2.8, 0.45, 0.4)
