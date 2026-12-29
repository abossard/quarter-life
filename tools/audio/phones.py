"""Telephones: the ringer, the handset, and what is on the line."""
from dsp import *
from feet import click
from registry import group, sound

group("Telephone")

# The station's phone shakes for RING seconds and rests for PAUSE. See game/station/desk_phone.gd.
RING, PAUSE = 1.25, 0.95


def _gong(r, f):
    """A small brass bell cup. Its modes come in pairs, and they are not a harmonic row."""
    rows = []
    for ratio, t60, a in ((1.0, 0.9, 0.75), (2.42, 0.75, 1.0), (4.30, 0.5, 0.8), (6.55, 0.32, 0.5), (9.1, 0.2, 0.35)):
        for s, w in ((1.0, 1.0), (1.0042, 0.6)):
            rows.append((f * ratio * s, t60, a * w * r.uniform(0.85, 1.0), r.uniform(0, 1.5)))
    return rows


@sound("phone_ring", "alarm", "a desk telephone rings: two bells and a clapper, 1.25 s on, 0.95 s off", 1, level=-5.0, loop=True, tags=("Telephone bell ringing", "Telephone", "Ringtone"))
def phone_ring(r, i):
    n = samples(RING + PAUSE)
    left, right = _gong(r, 1090), _gong(r, 1365)
    x = np.zeros(n)
    rate = 40.0  # strokes per second: the clapper follows a 20 Hz current
    case = [(330, 0.05, 0.8), (520, 0.045, 1.0), (810, 0.035, 0.7), (1240, 0.02, 0.5), (2100, 0.012, 0.3)]
    strokes = int(RING * rate)
    m = samples(1.0)
    cups = [hit(m, left, 0.10, r, 0.5), hit(m, right, 0.10, r, 0.5)]
    for k in range(strokes):
        g = min(1.0, 0.45 + k * 0.14) * r.uniform(0.82, 1.0)
        at = k / rate + r.normal(0, 0.0006) + 0.002
        # A cup that already sings takes a new stroke in any phase, so the ring shimmers.
        add(x, cups[k % 2] * r.uniform(0.75, 1), at, 0.8 * g, True)
        add(x, hit(samples(0.06), case, 0.4, r, 0.5), at, 1.1 * g, True)
        add(x, burst(0.02, r, [(500, 2500, -14, 0.0004, 0.014), (2500, 9000, -15, 0.0002, 0.01)], 0.4), at, g, True)
    # The armature hums under the bells.
    t = np.arange(n) / SR
    buzz = sum(np.sin(TAU * 20 * h * t + r.uniform(0, 6)) / h ** 0.6 for h in range(2, 24)) * np.clip((RING - t) / 0.02, 0, 1) * np.clip(t / 0.05, 0, 1)
    x += 0.03 * apply(buzz, bp(420, 0.8), wrap=True)
    return apply(x, hp(180), peak(2600, 3, 0.8), wrap=True)


@sound("phone_ring_far", "alarm", "the same bell two walls away, for the ambience", 1, level=-12.0, loud=-24.0, tags=("Telephone bell ringing", "Telephone"))
def phone_ring_far(r, i):
    one = phone_ring(rng("phone_ring/0"), 0)
    x = np.concatenate([one, one, silence(1.0)])
    h = room(r, (9, 4.5, 18), 1.6, 0.25, stereo=False)
    return apply(conv(x, h), lp(1500), hp(260))[:samples(6.5)]


@sound("phone_pickup", "touch", "a handset leaves its cradle: plastic, the hook springs up, the line opens", 3, level=-3.0, tags=("Telephone", "Clicking", "Thunk", "Clatter"))
def phone_pickup(r, i):
    x = silence(0.7)
    add(x, click(r, 0.07, 310, (1, 2.2, 3.9, 6.8), 0.8, 1.0, 0.8), 0.0, 0.8)
    n = samples(0.06)
    add(x, noise(n, r, -1, 900, 7000) * swell(n, 0.02, 0.03), 0.01, 0.10)
    add(x, click(r, 0.06, 440, (1, 1.9, 4.2), 0.8, 0.7, 0.9), 0.055 + r.uniform(0, 0.02), 0.5)
    add(x, click(r, 0.08, 620, (1, 2.7, 5.1), 1.0, 0.5, 1.1), 0.14 + r.uniform(0, 0.03), 0.55)  # the hook
    add(x, burst(0.12, r, [(250, 900, -8, 0.001, 0.05), (900, 3500, -3, 0.0006, 0.05), (3500, 10000, -5, 0.0004, 0.04)], 0.8, 300), 0.02, 0.7)  # it rattles in the cradle
    add(x, hit(samples(0.25), _gong(r, 1090), 0.6, r), 0.14, 0.05)  # it brushes the bell
    add(x, click(r, 0.03, 900, (1.5, 3.1), 1.0, 0.2, 0.7), 0.24, 0.25)
    return apply(x, hp(150), lp(12000))


@sound("phone_hangup", "touch", "the handset goes down, and the bell answers a little", 3, level=-1.0, tags=("Telephone", "Thunk", "Clicking", "Slam"))
def phone_hangup(r, i):
    x = silence(1.0)
    add(x, click(r, 0.10, 230, (1, 2.1, 4.0, 7.2), 0.9, 1.6, 0.9), 0.0, 1.2)
    add(x, click(r, 0.09, 270, (1, 2.4, 4.4), 0.8, 1.3, 0.8), r.uniform(0.028, 0.05), 0.9)
    add(x, click(r, 0.05, 620, (1, 2.7), 0.8, 0.5), 0.07, 0.3)
    add(x, burst(0.18, r, [(120, 450, -3, 0.001, 0.07), (450, 1500, -2, 0.0008, 0.06), (1500, 5000, -4, 0.0005, 0.05), (5000, 12000, -10, 0.0003, 0.03)], 0.8, 240), 0.0, 0.9)
    add(x, hit(samples(0.9), _gong(r, 1090) + _gong(r, 1365), 0.5, r), 0.004, 0.13)
    return apply(x, hp(110), lp(11000))


def _line(x):
    """Four kilohertz of copper."""
    return apply(x, hp(320, 4), lp(3300, 4), peak(1100, 3, 0.8), peak(2400, 4, 1.2))


@sound("line_click", "touch", "the line switches through", 5, level=-10.0, tags=("Clicking", "Tick"))
def line_click(r, i):
    x = silence(0.25)
    for k in range(r.integers(1, 4)):
        n = samples(0.03)
        add(x, noise(n, r, -2, 100, 6000) * decay(n, r.uniform(0.004, 0.02)), 0.01 + 0.05 * k + r.uniform(0, 0.02), r.uniform(0.4, 1))
    return _line(x)


@sound("phone_hum", "hum", "what a handset says when nobody speaks: hiss, mains, other people's crosstalk", 1, loop=True, level=-20.0, tags=("Static", "Hum", "White noise", "Pink noise", "Radio"))
def phone_hum(r, i):
    n = samples(7.0)
    t = np.arange(n) / SR
    x = 0.55 * noise(n, r, -2, 200, 5000) * (0.85 + 0.15 * drift(n, r, 3))
    for h in (3, 5, 7, 9, 15):
        x += 0.35 / h ** 0.5 * np.sin(TAU * 60 * h * t + r.uniform(0, 6))
    x += 1.4 * grit(n, r, 5, 400, 3000, (0.3, 2), 2.5, wrap=True)
    # Someone else talks on the next pair: only the melody of it comes through.
    voice = saw(np.round(118 * n / SR) * SR / n * (1 + 0.0 * t), n, None, 2600, 1.2) * np.clip(drift(n, r, 3.5) * 2 - 1.1, 0, 1) ** 2
    x += 0.10 * apply(voice, bp(620, 3), wrap=True) + 0.10 * apply(voice, bp(1500, 4), wrap=True)
    return apply(x, hp(320, 4), lp(3300, 4), wrap=True)


@sound("dial_tone", "hum", "a free line", 1, loop=True, level=-14.0, tags=("Dial tone", "Telephone"))
def dial_tone(r, i):
    n = samples(4.0)
    t = np.arange(n) / SR
    x = np.sin(TAU * 350 * t) + np.sin(TAU * 440 * t)
    x = drive(x * 0.5, 1.2) + 0.012 * noise(n, r, -2, 200, 4000)
    x += 0.02 * np.sin(TAU * 180 * t)
    return apply(x, hp(300), lp(3300), wrap=True)


@sound("busy_tone", "hum", "the other end is taken", 1, loop=True, level=-14.0, tags=("Busy signal", "Telephone"))
def busy_tone(r, i):
    n = samples(4.0)
    t = np.arange(n) / SR
    on = np.clip(np.minimum((t % 1.0) / 0.004, (0.5 - t % 1.0) / 0.004), 0, 1)
    x = (np.sin(TAU * 480 * t) + np.sin(TAU * 620 * t)) * on
    return apply(drive(x * 0.5, 1.2) + 0.012 * noise(n, r, -2, 200, 4000), hp(300), lp(3300), wrap=True)


@sound("ring_back", "hum", "what the caller hears while the other phone rings", 1, loop=True, level=-14.0, tags=("Telephone", "Dial tone", "Telephone bell ringing"))
def ring_back(r, i):
    n = samples(RING + PAUSE)
    t = np.arange(n) / SR
    on = np.clip(np.minimum(t / 0.01, (RING - t) / 0.02), 0, 1)
    x = (np.sin(TAU * 440 * t) + np.sin(TAU * 480 * t)) * on
    return apply(drive(x * 0.5, 1.3) + 0.015 * noise(n, r, -2, 200, 4000), hp(300), lp(3300), wrap=True)


@sound("phone_dial", "touch", "one digit on a rotary dial: wound up, let go", 3, level=-6.0, tags=("Telephone dialing, DTMF", "Ratchet, pawl", "Clicking", "Telephone"))
def phone_dial(r, i):
    turn = 0.22
    pulses = (4, 6, 8)[i]
    x = silence(turn + 0.5)
    n = samples(turn)
    add(x, noise(n, r, -1, 600, 8000) * swell(n, 0.05, 0.03) * (0.3 + 0.7 * drift(n, r, 80)), 0, 0.12)
    for k in range(9):
        add(x, click(r, 0.02, 800, (1, 2.6, 4.4), 0.8, 0.3), 0.02 + k * turn / 10, 0.16)
    add(x, click(r, 0.06, 420, (1, 2.3, 4.1), 0.8, 0.9), turn, 0.6)  # the finger stop
    for k in range(pulses):
        at = turn + 0.03 + k * 0.34 / pulses
        add(x, click(r, 0.03, 560, (1, 2.4, 5.2), 1.0, 0.5), at, 0.4)
    m = samples(0.34)
    add(x, motor_whirr(m, r), turn + 0.02, 0.16)
    add(x, click(r, 0.05, 380, (1, 2.4), 0.8, 0.8), turn + 0.37, 0.5)
    return apply(x, hp(160), lp(11000))


def motor_whirr(n, r):
    """The governor of a dial: a tiny flywheel on a worm gear."""
    t = np.arange(n) / SR
    x = np.sin(TAU * 415 * t + 0.8 * np.sin(TAU * 27 * t)) + 0.6 * np.sin(TAU * 1245 * t) + 0.4 * noise(n, r, 0, 1500, 7000)
    return x * swell(n, 0.03, 0.03)


@sound("phone_key", "touch", "one push button of a newer set", 4, level=-10.0, tags=("Clicking", "Telephone dialing, DTMF", "Tick"))
def phone_key(r, i):
    x = silence(0.2)
    add(x, click(r, 0.04, 480, (1, 2.3, 4.9), 0.9, 0.8), 0, 0.8)
    add(x, click(r, 0.03, 560, (1, 2.6), 0.6, 0.5), r.uniform(0.07, 0.1), 0.35)
    return apply(x, hp(200))
