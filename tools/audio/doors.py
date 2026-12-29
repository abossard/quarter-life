"""Doors, shutters, the lift, and stone that moves."""
from dsp import *
from feet import _creak, click
from registry import group, sound

group("Doors and lift")


def clunk(r, seconds, weight=1.0, ring=1.0, bright=1.0, sheet=70):
    """Heavy steel meets heavy steel. It never lands at once: edges touch, the leaf rocks, bolts jump in their holes."""
    n = samples(seconds)
    x = np.zeros(n)
    w, b = 4 * np.log2(weight), 4 * np.log2(bright)
    at, g = 0.0, 0.55
    for k in range(r.integers(4, 7)):
        x2 = burst(seconds, r, [(35, 110, 1 + w, 0.005, 0.30 * ring), (110, 350, 0, 0.003, 0.26 * ring), (350, 1200, -3, 0.0015, 0.22 * ring), (1200, 4000, -7 + b, 0.0008, 0.18 * ring), (4000, 13000, -13 + b, 0.0005, 0.12 * ring)], 0.75, 170)
        add(x, apply(x2, colour(r, 8, 90, 6000, 6, 2.5)), at, g)
        g = r.uniform(0.75, 1.0) if k == 0 else g * r.uniform(0.35, 0.75)
        at += r.exponential(0.013) + 0.004
    add(x, hit(n, plate(r, sheet, 64, 0.7 * ring, (1, 0.6), 0.4, spread=0.04), 1.0 / bright, r, 0.9), 0.008, 0.7)
    return x


def grind(n, r, speed, grain=1.0, bright=0.5):
    """Stone drags over stone. speed: a curve from 0 to 1. The slab hangs, slips, and shakes the floor."""
    jerk = np.clip(drift(n, r, 11) * 1.5 - 0.3, 0, 1) * (0.35 + 0.65 * drift(n, r, 47))
    rub = speed * (0.35 + 0.65 * jerk)
    x = np.zeros(n)
    for low, high, g in ((30, 90, 0.85), (90, 260, 0.75), (260, 800, 0.42), (800, 2400, 0.20), (2400, 7000, 0.12 * bright), (7000, 13000, 0.05 * bright)):
        band = apply(r.normal(0, 1, n), hp(low, 4), lp(high, 4))
        x += g * band / band.std() * rub * (0.35 + 0.65 * drift(n, r, 35 + low ** 0.6)) ** 1.4
    x += 0.7 * grit(n, r, rub * 900 * grain, 500, 5000, (0.2, 1.6), 2.6)
    return apply(x, colour(r, 18, 90, 5000, 7, 3))


def motor(n, r, speed, hum=48.0, teeth=11, rough=0.3, wrap=False):
    """An electric motor with a gearbox. speed: a curve, 1 at full speed. Hum, teeth and brushes all follow it."""
    sp = np.maximum(speed, 0.02)
    ph = TAU * np.cumsum(sp * hum) / SR
    if wrap:  # an even number of turns in the loop: one part of the sound has half the speed
        ph = ph * (np.round(ph[-1] / TAU / 2) * 2 * TAU) / ph[-1]
    wob = 1 + rough * (drift(n, r, 9) - 0.5)
    # Bearings and brushes shake every turn a little: without that it is an organ pipe.
    shake = 0.2 * noise(n, r, -4, 15, 500) * np.clip(speed, 0, 1)
    x = np.zeros(n)
    for k, a in ((1, 0.9), (2, 1.0), (3, 0.35), (4, 0.5), (6, 0.3), (8, 0.16)):
        x += a * np.sin(k * ph + 0.35 * shake + r.uniform(0, TAU))
    for k in (1, 2, 3):
        x += (0.34 / k) * np.sin(teeth * k * ph + k * shake + 0.35 * k * np.sin(ph) + r.uniform(0, TAU)) * (0.6 + 0.4 * drift(n, r, 13))
    side = np.sin(ph * 0.5) * 0.25 + 0.75
    brush = apply(noise(n, r, -1, 900, 9000), bp(2600, 0.7), wrap=wrap) * (0.7 + 0.3 * np.sin(2 * ph))
    air = apply(noise(n, r, -3, 60, 5000), bp(420, 0.5), wrap=wrap)
    return (x * 0.22 * side * wob + 0.12 * brush + 0.10 * air) * np.clip(speed, 0, 1) ** 0.8


def steam(n, r, env, low=1500, wrap=False):
    """A valve lets go: turbulence with a flutter on it."""
    x = noise(n, r, 1.5, 300, 17000)
    x = apply(x, hp(low), peak(3400, 6, 1.2), peak(7200, 5, 1.5), colour(r, 8, 1500, 12000, 4), wrap=wrap)
    return x / x.std() * env * (0.62 + 0.38 * drift(n, r, 70))


@sound("door_open", "door", "a room's blast door parts: bolts, a hiss, rails", 2, tags=("Door", "Sliding door", "Thunk", "Mechanisms"))
def door_open(r, i):
    n = samples(1.9)
    x = np.zeros(n)
    add(x, clunk(r, 0.7, 0.8, 0.7, 1.4, 95), 0.0, 0.9)
    add(x, clunk(r, 0.5, 0.6, 0.5, 1.8, 150), 0.09, 0.5)
    env = points(n, (0, 0), (0.05, 0), (0.09, 1), (0.25, 0.5), (0.6, 0.12), (1.1, 0))
    x += 0.22 * steam(n, r, env)
    run = points(n, (0, 0), (0.12, 0), (0.35, 1), (1.05, 0.9), (1.32, 0))
    x += 0.8 * motor(n, r, run, 74, 13)
    roll = apply(r.normal(0, 1, n), hp(60), lp(900)) * run * (0.4 + 0.6 * drift(n, r, 38)) ** 1.5
    x += 0.35 * roll + 0.5 * grit(n, r, 700 * run, 700, 6000, (0.2, 1.4), 2.4)
    add(x, clunk(r, 0.6, 1.1, 0.8, 0.9, 80), 1.28, 0.75)
    return apply(x, colour(rng("blast door"), 10, 120, 6000, 5), hp(32), lp(13000))


@sound("door_close", "door", "a room's blast door meets in the middle and bolts", 2, tags=("Door", "Sliding door", "Slam", "Thunk"))
def door_close(r, i):
    n = samples(2.2)
    x = np.zeros(n)
    run = points(n, (0, 0), (0.05, 0), (0.25, 1), (0.95, 1.05), (1.08, 0))
    x += 0.8 * motor(n, r, run, 70, 13)
    x += 0.35 * apply(r.normal(0, 1, n), hp(60), lp(900)) * run * (0.4 + 0.6 * drift(n, r, 38)) ** 1.5
    x += 0.5 * grit(n, r, 700 * run, 700, 6000, (0.2, 1.4), 2.4)
    add(x, clunk(r, 0.4, 0.5, 0.5, 1.4, 130), 0.0, 0.4)
    add(x, clunk(r, 1.0, 1.7, 1.2, 0.9, 62), 1.05, 1.4)
    add(x, clunk(r, 0.5, 0.5, 0.6, 1.9, 170), 1.22, 0.55)
    add(x, clunk(r, 0.5, 0.5, 0.6, 1.9, 190), 1.31, 0.5)
    x += 0.10 * steam(n, r, points(n, (0, 0), (1.3, 0), (1.36, 1), (1.6, 0.3), (2.0, 0)))
    return apply(x, colour(rng("blast door"), 10, 120, 6000, 5), hp(30), lp(13000))


@sound("door_locked", "door", "a door that does not open: the handle rattles", 2, level=-8.0, tags=("Door", "Knock", "Rattle", "Thunk"))
def door_locked(r, i):
    x = silence(0.9)
    for k, at in enumerate((0.0, 0.13, 0.27, 0.36)):
        add(x, clunk(r, 0.3, 0.4, 0.4, 1.6, 210), at + r.uniform(0, 0.02), 0.8 if k % 2 else 1.0)
        add(x, click(r, 0.06, 420, (1, 2.2, 4.1)), at + 0.02, 0.8)
    return apply(x, hp(60), lp(11000))


@sound("gate_open", "door", "the oak leaves of the great gate swing on their hinges", 1, level=-2.0, tags=("Creak", "Door", "Squeak", "Wood"))
def gate_open(r, i):
    n = samples(3.6)
    x = np.zeros(n)
    add(x, clunk(r, 0.9, 1.4, 0.7, 0.8, 85), 0.0, 1.0)  # the bar is lifted
    add(x, burst(0.5, r, [(50, 180, 0, 0.004, 0.25), (180, 700, -2, 0.002, 0.18), (700, 3000, -9, 0.001, 0.1)], 0.5), 0.02, 0.9)
    env = points(n, (0, 0), (0.2, 0.0), (0.5, 1), (1.4, 0.75), (2.0, 0.9), (2.5, 0.0))
    for body, g, sp in ((170, 1.0, 0.32), (245, 0.7, 0.5), (390, 0.4, 0.85)):
        m = samples(2.5)
        c = _creak(r, 2.5, body, sp) * (0.2 + 0.8 * drift(m, r, 4)) ** 1.6
        add(x, c, 0.2, 0.55 * g)
    x += 0.4 * grind(n, r, env, 0.4, 0.3)
    add(x, burst(0.7, r, [(35, 120, 2, 0.006, 0.35), (120, 500, -1, 0.004, 0.25), (500, 2000, -10, 0.002, 0.14)], 0.5), 2.45, 0.9)  # the leaves meet the wall
    return apply(x, hp(28), lp(9000))


@sound("gate_close", "door", "the great gate falls shut", 1, level=-2.0, tags=("Door", "Slam", "Creak", "Thunk"))
def gate_close(r, i):
    n = samples(3.4)
    x = np.zeros(n)
    for body, g, sp in ((180, 1.0, 0.4), (330, 0.5, 0.8)):
        m = samples(1.5)
        add(x, _creak(r, 1.5, body, sp) * (0.2 + 0.8 * drift(m, r, 4)) ** 1.6, 0.0, 0.4 * g)
    x += 0.3 * grind(n, r, points(n, (0, 0), (0.3, 0.8), (1.3, 1), (1.5, 0)), 0.4, 0.3)
    add(x, burst(1.4, r, [(30, 100, 5, 0.004, 0.7), (100, 350, 3, 0.003, 0.5), (350, 1200, -2, 0.0015, 0.3), (1200, 5000, -10, 0.001, 0.16)], 0.5), 1.5, 1.6)
    add(x, clunk(r, 0.9, 1.0, 0.8, 1.0, 90), 1.53, 0.8)
    add(x, clunk(r, 0.8, 0.9, 0.7, 1.2, 120), 2.1, 0.7)
    return apply(x, hp(26), lp(10000))


def _chain(n, r, rate, wrap=False):
    """Links run over an iron sheave. rate: links per second as a curve."""
    at = np.flatnonzero(np.diff(np.floor(np.cumsum(rate) / SR)) > 0) / SR
    x = np.zeros(n)
    for t in at:
        t += r.normal(0, 0.006)
        add(x, hit(samples(0.12), bar(r, r.uniform(900, 2600), r.uniform(0.015, 0.05), 0.98), 0.08, r, 0.9), t, 0.5 * r.uniform(0.3, 1), wrap)
        add(x, burst(0.08, r, [(150, 600, -9, 0.001, 0.05), (600, 2500, -5, 0.0005, 0.05), (2500, 9000, -3, 0.0003, 0.045), (9000, 15000, -9, 0.0002, 0.03)], 0.6), t, r.uniform(0.4, 1), wrap)
    return x


@sound("portcullis", "door", "the iron grille of the gatehouse goes up on its chain", 1, level=-3.0, tags=("Mechanisms", "Clang", "Rattle", "Ratchet, pawl", "Chain"))
def portcullis(r, i):
    n = samples(4.2)
    run = points(n, (0, 0), (0.1, 0.3), (0.5, 1), (2.6, 1), (3.0, 0.2), (3.15, 0))
    x = 0.8 * _chain(n, r, 17 * run)
    pawl = np.flatnonzero(np.diff(np.floor(np.cumsum(5.2 * run) / SR)) > 0) / SR
    for t in pawl:
        add(x, clunk(r, 0.35, 0.6, 0.5, 1.2, 160), t, 0.55 * r.uniform(0.7, 1))
    x += 0.55 * grind(n, r, run * 0.9, 0.7, 0.6)
    x += 0.12 * apply(noise(n, r, -2, 200, 4000), colour(r, 12, 200, 3000, 12, 14)) * run * drift(n, r, 6) ** 2
    add(x, clunk(r, 1.1, 1.8, 1.4, 1.0, 58), 3.08, 1.3)
    return apply(x, hp(30), lp(12000))


@sound("shutter", "door", "a steel roller shutter runs down or up", 1, level=-3.0, tags=("Sliding door", "Rattle", "Mechanisms", "Door", "Clatter"))
def shutter(r, i):
    n = samples(3.4)
    run = points(n, (0, 0), (0.06, 0.4), (0.9, 0.8), (2.2, 1.25), (2.38, 0))
    slats = np.flatnonzero(np.diff(np.floor(np.cumsum(16 * run) / SR)) > 0) / SR
    x = np.zeros(n)
    skin = colour(rng("shutter"), 20, 150, 5000, 8, 5)
    for t in slats:
        add(x, burst(0.13, r, [(90, 300, -7, 0.002, 0.08), (300, 1100, -3, 0.001, 0.09), (1100, 3800, -4, 0.0006, 0.07), (3800, 10000, -9, 0.0004, 0.05)], 0.6), t + r.normal(0, 0.005), r.uniform(0.45, 1.0))
    x += 0.4 * motor(n, r, run / 1.25, 58, 17)
    x += 0.12 * apply(r.normal(0, 1, n), hp(300), lp(5000)) * run * drift(n, r, 60) ** 1.5
    add(x, clunk(r, 1.0, 1.5, 1.5, 1.1, 66), 2.36, 1.5)
    add(x, clunk(r, 0.5, 0.6, 1.0, 1.3, 90), 2.47, 0.6)
    return apply(x, skin, hp(34), lp(12000))


@sound("blast_open", "door", "the big blast door of the keep: siren-proof, half a metre of steel", 1, level=-1.0, tags=("Mechanisms", "Hiss", "Steam", "Sliding door", "Thunk"))
def blast_open(r, i):
    n = samples(6.0)
    x = np.zeros(n)
    for k in range(4):
        add(x, clunk(r, 0.8, 1.2, 0.9, 1.1, 75 + 8 * k), 0.1 + 0.27 * k, 0.9)
    x += 0.3 * steam(n, r, points(n, (0, 0), (1.15, 0), (1.2, 1), (1.6, 0.55), (2.6, 0.1), (3.0, 0)))
    run = points(n, (0, 0), (1.3, 0), (2.0, 0.8), (3.0, 1), (4.6, 1), (5.0, 0))
    x += 0.9 * motor(n, r, run, 52, 9)
    x += 0.7 * grind(n, r, run, 0.4, 0.5)
    add(x, clunk(r, 1.4, 2.2, 1.5, 0.8, 48), 4.95, 1.5)
    return apply(x, hp(26), lp(12000))


@sound("blast_close", "door", "the big blast door comes home", 1, level=-1.0, tags=("Mechanisms", "Slam", "Thunk", "Door"))
def blast_close(r, i):
    n = samples(5.6)
    run = points(n, (0, 0), (0.1, 0), (0.7, 0.8), (1.5, 1), (2.9, 1), (3.05, 0))
    x = 0.9 * motor(n, r, run, 50, 9) + 0.7 * grind(n, r, run, 0.4, 0.5)
    add(x, clunk(r, 0.6, 0.9, 0.6, 1.0, 90), 0.0, 0.7)
    add(x, clunk(r, 2.2, 2.6, 2.0, 0.8, 42), 3.0, 2.0)
    for k in range(4):
        add(x, clunk(r, 0.8, 1.0, 0.9, 1.2, 80 + 9 * k), 3.6 + 0.24 * k, 0.8)
    return apply(x, hp(24), lp(12000))


@sound("stone_slide", "door", "a slab of the castle moves: walls close, floors come up", 3, tags=("Rumble", "Scrape", "Thunk"))
def stone_slide(r, i):
    s = r.uniform(1.6, 2.3)
    n = samples(s + 0.9)
    x = grind(n, r, points(n, (0, 0), (0.12, 0.9), (s * 0.6, 1), (s, 0.8), (s + 0.04, 0)))
    add(x, burst(0.8, r, [(28, 90, 6, 0.004, 0.5), (90, 300, 4, 0.003, 0.35), (300, 1100, -1, 0.0015, 0.2), (1100, 5000, -9, 0.001, 0.12)], 0.6), s, 1.0)
    m = samples(0.7)
    add(x, grit(m, r, 500 * decay(m, 0.6), 1200, 8000, (0.2, 1.4), 2.6), s + 0.02, 0.9)
    return apply(x, hp(26), lp(10000))


@sound("station_rise", "door", "a workstation comes up out of the floor", 1, tags=("Mechanisms", "Thunk", "Hydraulic", "Sliding door"))
def station_rise(r, i):
    n = samples(2.7)
    run = points(n, (0, 0), (0.05, 0), (0.2, 1), (0.7, 0.9), (0.86, 0))
    x = 0.6 * grind(n, r, run, 0.8, 0.8)
    whine = points(n, (0, 0), (0.05, 0), (0.75, 1.0), (0.9, 0.0))
    x += 0.7 * motor(n, r, whine, 62, 12)
    mast = points(n, (0, 0), (0.55, 0), (0.75, 1), (1.3, 0.8), (1.42, 0))
    x += 0.5 * motor(n, r, mast, 110, 9)
    x += 0.12 * steam(n, r, points(n, (0, 0), (0.02, 1), (0.2, 0.3), (0.5, 0)))
    add(x, clunk(r, 0.5, 0.9, 0.7, 1.0, 110), 0.0, 0.7)
    add(x, clunk(r, 0.6, 1.0, 0.8, 1.0, 95), 0.84, 1.0)
    add(x, clunk(r, 0.4, 0.5, 0.7, 1.5, 180), 1.38, 0.6)
    for k in range(9):  # the things on the desk drop into place
        add(x, click(r, 0.07, r.uniform(260, 620), (1, 2.4, 4.4)), 1.2 + 0.7 * r.uniform(0, 1), r.uniform(0.12, 0.4))
    x += 0.35 * grit(n, r, 260 * points(n, (0, 1), (1.2, 0.3), (2.0, 0)), 1500, 8000, (0.2, 1.2), 2.6)
    return apply(x, hp(34), lp(13000))


@sound("station_fold", "door", "a workstation folds into the floor", 1, tags=("Mechanisms", "Thunk", "Sliding door"))
def station_fold(r, i):
    n = samples(2.6)
    x = np.zeros(n)
    for k in range(6):
        add(x, click(r, 0.07, r.uniform(260, 620), (1, 2.4, 4.4)), 0.05 + 0.06 * k, r.uniform(0.3, 0.5))
    x += 0.5 * motor(n, r, points(n, (0, 0), (0.25, 0), (0.4, 1), (0.8, 0.7), (0.95, 0)), 105, 9)
    run = points(n, (0, 0), (0.75, 0), (0.95, 1), (1.6, 0.8), (1.78, 0))
    x += 0.7 * motor(n, r, run, 58, 12) + 0.6 * grind(n, r, run, 0.8, 0.7)
    add(x, clunk(r, 0.4, 0.5, 0.7, 1.4, 170), 0.9, 0.6)
    add(x, clunk(r, 0.8, 1.4, 0.8, 0.9, 80), 1.76, 1.2)
    x += 0.10 * steam(n, r, points(n, (0, 0), (1.78, 0), (1.8, 1), (2.1, 0.2), (2.4, 0)))
    return apply(x, hp(32), lp(12000))


# --- the lift -----------------------------------------------------------------------------------------------------------------

@sound("lift_start", "door", "the lift's brake lets go and the motor pulls", 1, level=-6.0, tags=("Mechanisms", "Thunk", "Electric motor"))
def lift_start(r, i):
    n = samples(1.8)
    x = np.zeros(n)
    add(x, click(r, 0.1, 210, (1, 2.3, 4.7, 9), 1.0, 1.4, 1.2), 0.0, 0.8)
    add(x, clunk(r, 0.8, 1.2, 0.8, 0.8, 72), 0.12, 1.1)
    run = points(n, (0, 0), (0.12, 0), (1.0, 1), (1.4, 0.9), (1.8, 0))
    x += 1.0 * motor(n, r, run, 48, 15)
    x += 0.5 * _chain(n, r, 9 * run)
    return apply(x, hp(30), lp(11000))


@sound("lift_loop", "engine", "the lift under way, in the cab", 1, loop=True, tags=("Mechanisms", "Electric motor", "Engine", "Hum"))
def lift_loop(r, i):
    n = samples(6.0)
    x = 1.0 * motor(n, r, 0.94 + 0.06 * drift(n, r, 1.2), 48, 15, wrap=True)
    x += 0.09 * apply(noise(n, r, -4, 25, 1200), colour(r, 12, 60, 900, 6, 3), wrap=True) * (0.6 + 0.4 * drift(n, r, 5))
    for k in range(8):  # the guide rail has joints
        at = 0.75 * k + r.normal(0, 0.01)
        add(x, burst(0.2, r, [(60, 220, -4, 0.003, 0.12), (220, 900, -8, 0.002, 0.08), (900, 4000, -15, 0.001, 0.05)], 0.5), at, 0.6, True)
    for k in range(5):
        add(x, hit(samples(0.2), bar(r, r.uniform(600, 1500), 0.08), 0.3, r, 0.5), r.uniform(0, 6), 0.3, True)
    return x


@sound("lift_stop", "door", "the lift settles on a floor and the brake bites", 1, level=-6.0, tags=("Mechanisms", "Thunk", "Hiss"))
def lift_stop(r, i):
    n = samples(1.9)
    run = points(n, (0, 0.9), (0.45, 0.35), (0.62, 0))
    x = 0.9 * motor(n, r, run, 48, 15) * swell(n, 0.05, 0.1)
    add(x, clunk(r, 0.9, 1.5, 0.9, 0.8, 66), 0.6, 1.3)
    add(x, clunk(r, 0.4, 0.5, 0.6, 1.4, 150), 0.74, 0.5)
    x += 0.26 * steam(n, r, points(n, (0, 0), (0.7, 0), (0.74, 1), (1.0, 0.5), (1.6, 0)))
    return apply(x, hp(30), lp(13000))


@sound("lift_ding", "chime", "the bell of the lift", 1, level=-10.0, tags=("Ding", "Bell", "Ding-dong"))
def lift_ding(r, i):
    x = hit(samples(1.8), bell(r, 784, 1.6, 0.62, 1.0), 0.12, r)
    add(x, click(r, 0.05, 700, (1, 2.4)), 0, 0.02 * np.abs(x).max() * 10)
    return apply(x, hp(200))


@sound("chain", "door", "a chain is let down or pulled in", 3, level=-10.0, tags=("Rattle", "Clatter", "Chink, clink"))
def chain(r, i):
    n = samples(1.5)
    return apply(_chain(n, r, 26 * points(n, (0, 0.2), (0.3, 1), (0.9, 0.8), (1.3, 0))), hp(120), lp(13000))
