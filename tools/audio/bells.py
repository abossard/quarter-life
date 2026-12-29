"""Bells, chimes, the sounds of the screen, and the few notes that belong to the keep.

The keep has a motif of four notes, a quarter of a melody that never finishes: D A Bb F. The clock strikes it, the
announcer opens with it, a new room answers with it, and the title and the score are built on it."""
from desk import relay
from doors import clunk
from dsp import *
from feet import click
from registry import group, sound

group("Bells and calls")

D4, F4, A4, BB4, D5 = 293.66, 349.23, 440.0, 466.16, 587.33
MOTIF = (D4, A4, BB4, F4)


def tubular(r, f, t60=4.0, bright=0.8):
    """An orchestral chime: the pitch that one hears is the octave under modes 4, 5 and 6 of a tube."""
    out = []
    for k, (ratio, a) in enumerate(((0.49, 0.10), (0.92, 0.28), (1.47, 0.38), (2.0, 1.0), (2.99, 0.75), (4.02, 0.6), (5.23, 0.42), (6.6, 0.3), (8.1, 0.2), (9.8, 0.12))):
        for s, w in ((1.0, 1.0), (1.0009, 0.5)):
            out.append((f * ratio * s, t60 / (1 + 0.42 * k), a * w * bright ** max(0, k - 3), r.uniform(0, 1.0)))
    return out


def vibe(r, f, t60=2.4):
    """An aluminium bar over a tuned pipe."""
    return [(f, t60, 1.0), (f * 1.001, t60, 0.3), (f * 3.98, t60 * 0.28, 0.30), (f * 9.6, t60 * 0.08, 0.12), (f * 2.0, t60 * 0.4, 0.04)]


@sound("clock_tick", "hum", "the grandfather clock in the archive: tick, tock", 1, loop=True, level=-12.0, loud=-33.0, tags=("Tick-tock", "Clock", "Tick"))
def clock_tick(r, i):
    n = samples(4.0)
    x = np.zeros(n)
    for k in range(4):
        low = 1.0 if k % 2 == 0 else 0.86
        at = k * 1.0 + 0.05 + (0.012 if k % 2 else 0)
        case = [(f * low * (1 + r.normal(0, 0.003)), t, a) for f, t, a in ((212, 0.09, 0.9), (388, 0.07, 1.0), (655, 0.05, 0.7), (1040, 0.03, 0.5), (2230, 0.02, 0.5))]
        for d, g in ((0, 1.0), (0.021, 0.45), (0.034, 0.25)):  # drop, lock, recoil
            add(x, hit(samples(0.2), case, 0.3, r, 0.4), at + d, 2.0 * g, True)
            add(x, burst(0.04, r, [(400, 1500, -10, 0.0004, 0.025), (1500, 5000, -6, 0.0002, 0.015), (5000, 12000, -12, 0.0002, 0.008)], 0.4), at + d, 0.8 * g, True)
    return apply(x, hp(120), wrap=True)


def _strike(r, f, t60, seconds, soft=0.35):
    x = hit(samples(seconds), bell(r, f, t60, 0.97, 0.7), soft * 0.4, r)
    add(x, burst(0.09, r, [(300, 1200, -16, 0.0006, 0.06), (1200, 4000, -12, 0.0004, 0.05), (4000, 11000, -15, 0.0002, 0.03)], 0.4), 0, np.abs(x).max() * 1.5)
    return x


@sound("clock_chime", "chime", "the clock strikes one", 1, level=-8.0, tags=("Church bell", "Bell", "Chime", "Ding", "Gong"))
def clock_chime(r, i):
    return apply(_strike(r, 262, 4.5, 6.0), hp(80)) * swell(samples(6.0), 0.0005, 2.5)


@sound("clock_quarter", "chime", "the quarter: four notes, and the melody stays open", 1, level=-8.0, tags=("Bell", "Chime", "Church bell", "Change ringing (campanology)", "Tubular bells"))
def clock_quarter(r, i):
    x = silence(8.5)
    for k, f in enumerate(MOTIF):
        add(x, _strike(r, f * 2, 3.0, 4.5, 0.25), 0.02 + 0.92 * k, (1.0, 0.9, 0.95, 1.05)[k])
    return apply(x, hp(120)) * swell(len(x), 0.0005, 2.8)


@sound("bell_far", "sky", "a bell in the valley", 2, level=-14.0, tags=("Church bell", "Bell", "Change ringing (campanology)"))
def bell_far(r, i):
    x = silence(9.0)
    for k in range(3 + i):
        add(x, hit(samples(6.0), bell(r, (196, 220)[i], 7.0, 0.95, 0.9), 0.4, r), 0.05 + 1.9 * k * (1 + r.normal(0, 0.01)), r.uniform(0.85, 1))
    h = room(r, (120, 60, 180), 3.2, 0.1, 0.05, stereo=False)
    y = apply(conv(x, h), lp(2600), hp(90))[:samples(10.0)]
    return y * swell(len(y), 0.01, 3.0)


def _hall(x, r, t60=2.6, wet=0.4, bright=0.45, size=(12, 8, 26)):
    """Puts a mono or stereo sound into a stereo hall."""
    x = np.atleast_2d(x)
    h = room(r, size, t60, bright, 0.018)
    dry = x if x.shape[0] == 2 else np.stack([x[0], x[0]])
    n = dry.shape[-1] + samples(t60 * 1.1)
    y = np.stack([conv(dry[c], h[c])[:n] for c in (0, 1)])
    y *= wet * np.sqrt((dry ** 2).sum() / ((y ** 2).sum() + 1e-12))
    y[:, :dry.shape[-1]] += dry
    return y


@sound("pa_chime", "chime", "two tones before the room's loudspeaker says something", 1, level=-6.0, tags=("Ding-dong", "Chime", "Doorbell", "Bell"))
def pa_chime(r, i):
    x = silence(3.0)
    for at, f, g in ((0.0, A4, 1.0), (0.46, F4, 1.0)):
        add(x, hit(samples(2.4), vibe(r, f, 2.2), 0.9, r), at, g)
        add(x, hit(samples(2.4), vibe(r, f * 1.4983, 1.6), 0.9, r), at, 0.18)
    return apply(x, hp(180)) * swell(len(x), 0.001, 1.2)


@sound("announcer_chime", "cue", "the keep's announcer clears her throat: the motif, quick and dry", 1, level=-6.0, tags=("Chime", "Tubular bells", "Bell", "Ding-dong"))
def announcer_chime(r, i):
    x = silence(3.4)
    for k, f in enumerate(MOTIF):
        add(x, hit(samples(2.6), tubular(r, f, 2.4, 0.72), 0.5, r), 0.01 + 0.19 * k, (0.8, 0.85, 0.9, 1.1)[k])
    return apply(x, hp(160)) * swell(len(x), 0.001, 1.6)


@sound("success", "cue", "an agent is done: three warm notes", 2, level=-10.0, tags=("Chime", "Ding", "Bell", "Glockenspiel", "Vibraphone"))
def success(r, i):
    x = silence(2.6)
    notes = ((D5, A4 * 2, D5 * 2), (F4 * 2, A4 * 2, D5 * 2))[i]
    for k, f in enumerate(notes):
        add(x, hit(samples(2.0), vibe(r, f, 1.7), 0.35, r), 0.01 + 0.105 * k, (0.7, 0.75, 1.0)[k])
        add(x, hit(samples(1.0), tubular(r, f, 0.9, 0.5), 0.2, r), 0.01 + 0.105 * k, 0.14)
    x *= swell(len(x), 0.001, 1.2)
    return apply(_hall(x, r, 1.4, 0.35), hp(180))


@sound("attention", "cue", "somebody needs you: a hand bell, twice, politely", 1, level=-9.0, tags=("Bell", "Ding", "Bicycle bell", "Ding-dong"))
def attention(r, i):
    x = silence(2.4)
    for at, g in ((0.0, 0.8), (0.17, 1.0)):
        add(x, hit(samples(1.8), bell(r, 1174, 1.5, 0.66, 1.4), 0.12, r), at, g)
        add(x, hit(samples(1.8), bell(r, 1480, 1.2, 0.6, 1.4), 0.12, r), at + 0.012, 0.4 * g)
    x *= swell(len(x), 0.001, 1.0)
    return apply(_hall(x, r, 1.2, 0.3), hp(250))


def brass(f, n, r, bright, players=3):
    """A few horns in unison: the louder, the brighter, and none of them quite in tune."""
    out = np.zeros(n)
    t = np.arange(n) / SR
    for _ in range(players):
        vib = 1 + 0.0035 * np.sin(TAU * r.uniform(4.6, 5.6) * t + r.uniform(0, 6)) * np.clip(t / 0.5, 0, 1) + r.normal(0, 0.0016)
        scoop = 1 - 0.018 * np.exp(-t / r.uniform(0.03, 0.05))
        ph = TAU * np.cumsum(f * vib * scoop) / SR + r.uniform(0, 6)
        for k in range(1, int(min(26, 7500 / f)) + 1):
            cut = 380 + 2600 * bright
            out += np.sin(k * ph) / k ** 0.55 * np.exp(-np.maximum(0, k * f - 260) / cut)
    out = apply(out, peak(520, 4, 1.2), peak(1250, 3, 1.5))
    return out / players


def boom(r, seconds=2.6, f=46.0):
    """A very large drum, far down."""
    n = samples(seconds)
    t = np.arange(n) / SR
    x = np.sin(TAU * (f * t + 14 * 0.05 * (1 - np.exp(-t / 0.05)))) * decay(n, seconds * 0.8)
    x += 0.4 * np.sin(TAU * f * 1.59 * t) * decay(n, seconds * 0.4) + 0.2 * np.sin(TAU * f * 2.3 * t) * decay(n, seconds * 0.25)
    add(x, burst(0.4, r, [(40, 140, -4, 0.003, 0.25), (140, 500, -9, 0.002, 0.14), (500, 2200, -20, 0.001, 0.06)], 0.5), 0, 0.8)
    return x * np.clip(t / 0.003, 0, 1)


@sound("room_fanfare", "cue", "a new room has opened: stone, horns, the motif in bells", 1, loud=-17.0, level=-6.0, tags=("Music", "Fanfare", "Brass instrument", "French horn", "Orchestra"))
def room_fanfare(r, i):
    n = samples(4.6)
    x = np.zeros((2, n))
    add(x, pan(boom(r, 2.6), 0), 0.02, 0.9)
    add(x, pan(boom(r, 2.6, 52), 0), 1.12, 0.6)
    for k, (f, at, d) in enumerate(((D4, 0.02, 0.5), (A4, 0.38, 0.5), (D5, 0.74, 0.5), (F4 * 2, 1.12, 2.1))):
        m = samples(d + 0.35)
        env = points(m, (0, 0), (0.05, 0.9), (0.16, 0.72), (d, 0.85), (d + 0.33, 0))
        for g, j, w in ((1.0, f, -0.25), (0.6, f / 2, 0.3), (0.5, f * (0.749 if k != 3 else 0.6674), 0.1)):
            add(x, pan(brass(j, m, r, 0.35 + 0.18 * k) * env, w), at, 0.16 * g)
    for k, f in enumerate((D4, A4, BB4, F4)):
        add(x, pan(hit(samples(2.4), tubular(r, f * 2, 2.6, 0.85), 0.3, r), -0.5 + 0.33 * k), 1.3 + 0.21 * k, 0.8)
    m = samples(1.6)
    add(x, pan(apply(noise(m, r, 0, 4000, 14000), peak(7000, 6, 1)) * swell(m, 1.1, 0.4), 0.2), 0.0, 0.03)  # a cymbal that swells into the chord
    return apply(_hall(x, r, 2.4, 0.5), hp(30))


@sound("title_sting", "cue", "the title: a deep strike, the four notes, and a quarter of silence", 1, loud=-16.0, level=-3.0, tags=("Music", "Tubular bells", "Scary music", "Ambient music", "Bell"))
def title_sting(r, i):
    n = samples(9.5)
    x = np.zeros((2, n))
    m = samples(1.5)  # it is sucked in before it strikes
    rev = apply(noise(m, r, -3, 60, 6000), peak(293, 9, 3), peak(440, 9, 4))
    add(x, spin(rev, r) * np.linspace(0, 1, m) ** 3.5, 0.0, 0.32)
    at = 1.5
    add(x, pan(boom(r, 4.0, 36.7), 0), at, 1.2)
    add(x, pan(clunk(r, 2.0, 2.2, 2.0, 0.7, 48), 0), at, 0.5)
    k = samples(7.5)
    env = points(k, (0, 0), (0.25, 1), (3.0, 0.75), (5.0, 0.55), (7.4, 0))
    t = np.arange(k) / SR
    for f, g, w in ((73.42, 1.0, 0.0), (110.0, 0.55, -0.5), (146.83, 0.5, 0.4), (174.61, 0.28, -0.3), (220.0, 0.22, 0.6)):
        for c in (-0.12, 0.13):
            v = saw(f * (1 + c * 0.012), k, r, 2600, 1.25)
            v = moving(v, lambda q, s: 1 / (1 + (q / (240 + 900 * np.exp(-s / 1.6))) ** 4))
            add(x, pan(v * env * (0.85 + 0.15 * np.sin(TAU * 0.4 * t + r.uniform(0, 6))), np.clip(w + 4 * c, -1, 1)), at, 0.17 * g)
    for j, f in enumerate(MOTIF):
        add(x, pan(hit(samples(5.0), tubular(r, f, 5.0, 0.86), 0.35, r), (-0.4, -0.1, 0.2, 0.45)[j]), at + 0.55 + 0.75 * j, (0.8, 0.85, 0.9, 1.0)[j])
        add(x, pan(hit(samples(3.0), vibe(r, f * 2, 2.5), 0.6, r), (0.4, 0.1, -0.2, -0.45)[j]), at + 0.55 + 0.75 * j, 0.22)
    m = samples(3.4)
    add(x, spin(apply(noise(m, r, 0, 900, 9000), peak(2349, 12, 9), peak(3729, 10, 9)), r) * swell(m, 1.6, 1.6), at + 2.4, 0.03)
    y = _hall(x, r, 4.2, 0.55, 0.4, (26, 16, 60))
    return apply(y, hp(26)) * swell(y.shape[-1], 0.05, 4.0)


@sound("build_done", "cue", "the keep stands: the last stone falls into place", 1, loud=-17.0, level=-6.0, tags=("Thump, thud", "Boom", "Music", "Bell", "Rumble"))
def build_done(r, i):
    n = samples(3.5)
    x = np.zeros((2, n))
    add(x, pan(boom(r, 3.2, 41), 0), 0.02, 1.0)
    add(x, pan(burst(1.2, r, [(30, 110, 2, 0.004, 0.6), (110, 400, 0, 0.003, 0.4), (400, 1500, -6, 0.0015, 0.2), (1500, 6000, -14, 0.001, 0.12)], 0.6), 0), 0.02, 0.8)
    for f, w in ((D4 / 2, 0), (D4, -0.3), (A4, 0.3)):
        add(x, pan(hit(samples(3.2), tubular(r, f, 3.4, 0.7), 0.7, r), w), 0.03, 0.7)
    return apply(_hall(x, r, 3.0, 0.5), hp(26))


@sound("applause", "door", "people clap for one of theirs", 2, loud=-22.0, level=-9.0, tags=("Applause", "Clapping", "Cheering"))
def applause(r, i):
    from feet import clap_of
    x = silence(4.2)
    for who in range(34):
        f, rate, near = r.uniform(700, 1700), r.uniform(3.6, 5.6), r.uniform(0.25, 1.0)
        start, stop = r.uniform(0, 0.5), r.uniform(2.4, 3.9)
        at = start
        while at < stop:
            fade = np.clip((stop - at) / 0.8, 0.25, 1)
            add(x, clap_of(r, f * r.uniform(0.93, 1.07)), at, near * fade * r.uniform(0.5, 1))
            at += r.normal(1, 0.07) / rate
    return apply(x, hp(250), lp(11000))


# --- the screen -------------------------------------------------------------------------------------------------------------

group("Screen")

# One family: a small mechanism that clicks, and a short wooden or glassy note from the motif behind it.


def _note(r, f, t60=0.12, soft=0.5, glass=0.25):
    """A thumbed steel tongue in a little box."""
    return hit(samples(t60 * 2.2), [(f, t60, 1.0), (f * 2.0, t60 * 0.4, 0.10), (f * 5.4, t60 * 0.22, glass), (f * 0.5, t60 * 0.5, 0.22), (f * 9.1, t60 * 0.10, glass * 0.6)], soft, r)


def _ui(r, seconds, clicks=(), notes=(), wet=0.12):
    x = silence(seconds)
    for at, low, g in clicks:
        add(x, click(r, 0.035, low, (1, 2.3, 4.4, 7.2), 0.9, 0.6, 0.8), at, 0.5 * g)
    for at, f, g, t60 in notes:
        add(x, _note(r, f, t60), at, 1.9 * g)
    y = _hall(x, r, 0.5, wet, 0.6, (3.1, 2.6, 4.2))
    return apply(y, hp(160)) * swell(y.shape[-1], 0.0005, 0.15)


@sound("ui_focus", "ui", "the crosshair rests on something that can be used", 3, loud=-30.0, tags=("Tick", "Clicking"))
def ui_focus(r, i):
    return _ui(r, 0.12, ((0, 900, 0.5),), ((0.002, D5 * (1, 1.0, 1.122)[i], 0.35, 0.05),))


@sound("ui_move", "ui", "the selection moves to the next line", 4, loud=-29.0, tags=("Tick", "Clicking"))
def ui_move(r, i):
    return _ui(r, 0.12, ((0, 760, 0.8),), ((0.001, D4 * 2 * (1, 1.122, 1.0, 0.89)[i], 0.22, 0.04),))


@sound("ui_select", "ui", "yes, this one", 2, tags=("Clicking", "Tick", "Ding"))
def ui_select(r, i):
    return _ui(r, 0.4, ((0, 520, 1.0),), ((0.004, D5, 0.8, 0.12), (0.055, A4 * 2, 0.8, 0.16)))


@sound("ui_open", "ui", "a panel opens", 1, tags=("Clicking", "Whoosh, swoosh, swish", "Ding"))
def ui_open(r, i):
    x = _ui(r, 0.5, ((0, 420, 1.0), (0.07, 700, 0.5)), ((0.01, D4 * 2, 0.6, 0.13), (0.06, A4 * 2, 0.6, 0.16)))
    n = samples(0.22)
    add(x, spin(noise(n, r, -1, 900, 9000), r) * swell(n, 0.1, 0.11), 0, 0.035)
    return x


@sound("ui_close", "ui", "a panel closes", 1, tags=("Clicking", "Whoosh, swoosh, swish"))
def ui_close(r, i):
    x = _ui(r, 0.5, ((0.05, 380, 1.0),), ((0.0, A4 * 2, 0.5, 0.10), (0.05, D4 * 2, 0.6, 0.14)))
    n = samples(0.16)
    add(x, spin(noise(n, r, -1, 700, 7000), r) * swell(n, 0.08, 0.07), 0, 0.03)
    return x


@sound("ui_cancel", "ui", "never mind", 1, tags=("Clicking", "Tick"))
def ui_cancel(r, i):
    return _ui(r, 0.4, ((0, 430, 1.0),), ((0.004, A4, 0.8, 0.10), (0.06, D4, 0.9, 0.14)))


@sound("ui_deny", "ui", "that is not allowed: two dull knocks", 1, loud=-22.0, tags=("Thump, thud", "Knock", "Buzzer"))
def ui_deny(r, i):
    x = silence(0.5)
    for at in (0.0, 0.11):
        add(x, hit(samples(0.2), [(BB4 / 4, 0.12, 1.0), (A4 / 4 * 1.5, 0.10, 0.8), (A4, 0.05, 0.35), (BB4 * 2, 0.03, 0.2)], 1.4, r), at, 2.4)
        add(x, click(r, 0.05, 260, (1, 2.3, 4.4), 0.8, 1.2, 0.5), at, 0.5)
    return apply(_hall(x, r, 0.5, 0.12, 0.6, (3.1, 2.6, 4.2)), hp(70))


@sound("ui_error", "ui", "it did not work: the note falls and a relay drops out", 1, loud=-22.0, tags=("Clicking", "Buzzer", "Thump, thud"))
def ui_error(r, i):
    x = _ui(r, 0.7, ((0, 420, 1.0), (0.19, 300, 1.0)), ((0.004, BB4, 0.9, 0.16), (0.10, A4, 0.8, 0.14), (0.19, BB4 / 2, 1.0, 0.25), (0.19, A4 / 2, 0.8, 0.25)))
    return x


@sound("ui_send", "ui", "the message leaves: it drops into the pneumatic post", 1, loud=-22.0, tags=("Whoosh, swoosh, swish", "Clicking", "Pop"))
def ui_send(r, i):
    x = _ui(r, 0.75, ((0, 480, 1.0),), ((0.01, D5, 0.6, 0.10), (0.06, A4 * 2, 0.6, 0.10), (0.11, D5 * 2, 0.6, 0.20)))
    n = samples(0.5)
    air = np.stack([moving(noise(n, r, -1), lambda f, s: resonance(f, 500 * 6 ** (s / 0.5), 0.35) + 0.5 * resonance(f, 1000 * 6 ** (s / 0.5), 0.25)) for _ in (0, 1)])
    add(x, air / air.std() * swell(n, 0.12, 0.33), 0.03, 0.045)
    return x


@sound("ui_type", "ui", "a letter appears in your message", 5, loud=-31.0, tags=("Typing", "Computer keyboard", "Tick", "Clicking"))
def ui_type(r, i):
    return _ui(r, 0.09, ((0, r.uniform(600, 820), 1.0), (0.045, 900, 0.25)), (), 0.08)


@sound("ui_toast", "ui", "a line comes up at the edge of the screen", 1, loud=-26.0, tags=("Ding", "Clicking"))
def ui_toast(r, i):
    return _ui(r, 0.4, ((0, 800, 0.5),), ((0.0, A4 * 2, 0.7, 0.18),))


@sound("ui_approve", "ui", "you said yes to somebody: a rubber stamp and a clear note", 1, loud=-20.0, tags=("Thunk", "Ding", "Thump, thud"))
def ui_approve(r, i):
    x = _ui(r, 0.9, ((0.0, 300, 1.4),), ((0.10, D5, 0.7, 0.25), (0.10, A4 * 2, 0.6, 0.25), (0.17, D5 * 2, 0.7, 0.35)))
    add(x, pan(burst(0.2, r, [(90, 300, 0, 0.002, 0.08), (300, 1200, -5, 0.001, 0.05), (1200, 5000, -12, 0.0005, 0.03)], 0.5), 0), 0, 0.8)
    return x


@sound("rec_start", "ui", "the recorder runs: a key goes down, the tape takes hold, a rising note", 1, loud=-22.0, tags=("Clicking", "Thunk", "Mechanisms"))
def rec_start(r, i):
    x = _ui(r, 0.55, ((0.0, 260, 1.3), (0.045, 520, 0.7)), ((0.05, A4, 0.6, 0.09), (0.13, D5, 0.7, 0.16)))
    from doors import motor
    n = samples(0.35)
    add(x, pan(motor(n, r, points(n, (0, 0), (0.05, 0.2), (0.25, 1), (0.35, 1)), 90, 7) * swell(n, 0.05, 0.12), 0), 0.03, 0.25)
    return x


@sound("rec_stop", "ui", "the key jumps up again: a falling note", 1, loud=-22.0, tags=("Clicking", "Thunk", "Mechanisms"))
def rec_stop(r, i):
    return _ui(r, 0.5, ((0.0, 300, 1.3), (0.03, 620, 0.6)), ((0.03, D5, 0.6, 0.09), (0.11, A4, 0.7, 0.16)))
