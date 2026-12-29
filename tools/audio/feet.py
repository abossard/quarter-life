"""Feet, jumping, the crowbar and other work of the hands."""
from dsp import *
from registry import group, sound

group("Feet and body")


def _roll(r, seconds, heel, toe, scuff, gap=None):
    """Heel, roll, ball of the foot: what a step is made of on any ground."""
    x = silence(seconds)
    gap = gap or r.uniform(0.085, 0.135)
    add(x, heel, 0.004)
    add(x, scuff, 0.004 + gap * r.uniform(0.2, 0.5))
    n = len(toe)
    soft = np.clip(np.arange(n) / samples(r.uniform(0.006, 0.014)), 0, 1)
    add(x, toe * soft, 0.004 + gap, r.uniform(0.35, 0.65))
    return x


def _thud(r, f, t60, g):
    n = samples(t60 * 1.5)
    t = np.arange(n) / SR
    return g * np.sin(TAU * (f * t + f * 0.5 * 0.02 * (1 - np.exp(-t / 0.02)))) * decay(n, t60) * np.clip(t / 0.002, 0, 1)


def _shoe(r):
    """One pair of shoes for all steps: the same dents in the spectrum, a little moved from step to step."""
    return colour(rng("shoe"), 14, 180, 8000, 6.0)


@sound("step_stone", "step", "footstep on flagstones and masonry", 8, tags=("Walk, footsteps", "Run"))
def step_stone(r, i):
    def blow():
        k = r.uniform(0.8, 1.25)
        x = burst(0.16, r, [(70, 220, -9, 0.002, 0.07), (220, 600, -6, 0.001, 0.08), (600, 1900, -1, 0.0008, 0.08 * k), (1900, 5500, -2, 0.0006, 0.07 * k), (5500, 12000, -9, 0.0004, 0.05)], 0.55)
        add(x, hit(samples(0.1), plate(r, 210, 12, 0.03, spread=0.08), 0.8, r, 0.6), 0, 1.6)
        return x
    scuff = burst(0.24, r, [(500, 1800, -13, 0.03, 0.2), (1800, 5500, -9, 0.035, 0.24), (5500, 12000, -15, 0.03, 0.2)], 0.9, 420)
    x = _roll(r, 0.42, blow(), blow(), scuff)
    n = samples(0.26)
    add(x, grit(n, r, 900 * swell(n, 0.05, 0.2), 1800, 8000, (0.3, 1.8), 2.4) * swell(n, 0.03, 0.2), 0.01, 1.3)
    return apply(x, _shoe(r), hp(55), lp(13000))


@sound("step_tile", "step", "footstep on marble, tiles and slate", 6, tags=("Walk, footsteps",))
def step_tile(r, i):
    def blow():
        k = r.uniform(0.85, 1.2)
        x = burst(0.16, r, [(80, 260, -10, 0.0015, 0.05), (260, 700, -6, 0.0008, 0.05), (700, 2200, 0, 0.0005, 0.045 * k), (2200, 6500, -1, 0.0004, 0.04 * k), (6500, 14000, -9, 0.0003, 0.025)], 0.45)
        add(x, hit(samples(0.12), plate(r, 390, 18, 0.045, spread=0.06), 0.4, r, 0.4), 0, 2.2)
        return x
    scuff = burst(0.16, r, [(800, 2500, -16, 0.02, 0.16), (2500, 8000, -13, 0.025, 0.2)], 0.9, 420)
    return apply(_roll(r, 0.36, blow(), blow(), scuff), _shoe(r), hp(70), lp(14000))


@sound("step_metal", "step", "footstep on steel plate", 8, tags=("Walk, footsteps",))
def step_metal(r, i):
    spot = (r.uniform(0.25, 0.75), r.uniform(0.25, 0.75))
    sheet = plate(r, 71, 60, 0.30, (1.0, 0.7), 0.35, spot, 0.012)

    def blow():
        x = burst(0.5, r, [(60, 200, -5, 0.002, 0.14), (200, 700, -4, 0.001, 0.15), (700, 2400, -3, 0.0006, 0.13), (2400, 7000, -4, 0.0004, 0.12), (7000, 14000, -10, 0.0003, 0.09)], 0.6)
        add(x, hit(samples(0.5), sheet, 0.25, r, 0.8), 0, 0.25)
        return x
    scuff = burst(0.2, r, [(900, 3000, -14, 0.03, 0.2), (3000, 9000, -13, 0.03, 0.2)], 0.9, 420)
    x = _roll(r, 0.75, blow(), blow(), scuff)
    # The plate is not screwed down everywhere: it claps back.
    for k in range(r.integers(2, 6)):
        add(x, burst(0.05, r, [(900, 3000, -8, 0.0003, 0.03), (3000, 9000, -6, 0.0003, 0.02)], 0.3), 0.018 + 0.028 * k + r.uniform(0, 0.02), r.uniform(0.1, 0.5) * 0.8 ** k)
    return apply(x, _shoe(r), hp(55), lp(12500))


@sound("step_grate", "step", "footstep on a grating or a catwalk", 8, tags=("Walk, footsteps",))
def step_grate(r, i):
    def blow():
        x = burst(0.5, r, [(90, 300, -9, 0.002, 0.06), (300, 1000, -3, 0.001, 0.13), (1000, 3500, -2, 0.0006, 0.15), (3500, 9000, -5, 0.0004, 0.12), (9000, 15000, -13, 0.0003, 0.05)], 0.6)
        for k in range(12):  # many bars, each a little different, under one boot
            add(x, hit(samples(0.35), bar(r, r.uniform(420, 1900), r.uniform(0.05, 0.16), 0.9), 0.15, r, 0.7), abs(r.normal(0, 0.006)), 0.22 * r.uniform(0.2, 1))
        return x
    scuff = burst(0.22, r, [(700, 2500, -16, 0.03, 0.16), (2500, 8000, -13, 0.03, 0.16)], 0.95, 500)
    x = _roll(r, 0.7, blow(), blow(), scuff)
    for k in range(9):
        add(x, hit(samples(0.05), bar(r, r.uniform(1500, 4200), 0.04), 0.1, r, 0.5), r.uniform(0.02, 0.28), r.uniform(0.05, 0.4))
    return apply(x, _shoe(r), hp(80), lp(12000))


@sound("step_wood", "step", "footstep on planks", 8, tags=("Walk, footsteps", "Wood"))
def step_wood(r, i):
    k = r.uniform(0.9, 1.12)
    plank = [(f * k * (1 + r.normal(0, 0.03)), t, a * r.uniform(0.5, 1)) for f, t, a in
             ((104, 0.08, 1.0), (176, 0.07, 0.9), (243, 0.06, 0.8), (331, 0.05, 0.8), (447, 0.045, 0.7), (590, 0.035, 0.6), (840, 0.025, 0.5), (1270, 0.015, 0.4))]

    def blow():
        x = burst(0.24, r, [(80, 260, -4, 0.003, 0.11), (260, 700, -1, 0.0015, 0.1), (700, 2200, -5, 0.001, 0.08), (2200, 6000, -12, 0.0008, 0.06), (6000, 12000, -20, 0.0005, 0.05)], 0.5)
        add(x, hit(samples(0.16), plank, 1.0, r, 0.6), 0, 2.5)
        return x
    scuff = burst(0.2, r, [(300, 1200, -13, 0.03, 0.18), (1200, 5000, -14, 0.03, 0.2)], 0.9, 420)
    x = _roll(r, 0.45, blow(), blow(), scuff)
    if i % 3 == 2:
        add(x, _creak(r, 0.2, 330 * k, 0.5), 0.05, 0.12)
    # Loose boards knock against their nails.
    for _ in range(3):
        add(x, burst(0.04, r, [(300, 2500, -14, 0.0005, 0.03)], 0.3), r.uniform(0.02, 0.2), r.uniform(0.3, 1))
    return apply(x, _shoe(r), hp(60), lp(9500))


def _creak(r, seconds, body, speed=1.0):
    """Stick and slip: a train of small slips whose rate wanders, through a wooden body."""
    n = samples(seconds)
    rate = drift(n, r, 9, 60, 210) * speed
    slips = np.zeros(n)
    at = np.flatnonzero(np.diff(np.floor(np.cumsum(rate) / SR)) > 0)
    slips[np.minimum(at + r.integers(0, 60, len(at)), n - 1)] = r.uniform(0.2, 1.0, len(at)) ** 1.5
    k = samples(0.005)
    slips = conv(slips, r.normal(0, 1, k) * decay(k, 0.004))[:n]  # each slip is a small tear, not a tick
    x = apply(slips, both(gain(1.0, bp(body, 4)), gain(0.8, bp(body * 1.7, 5)), gain(0.7, bp(body * 2.9, 5)), gain(0.5, bp(body * 4.6, 4)), gain(0.3, bp(body * 7.7, 3))), colour(r, 12, 300, 6000))
    return unit(x) * swell(n, seconds * 0.3, seconds * 0.4)


@sound("step_carpet", "step", "footstep on carpet and rugs", 6, level=-12.0, tags=("Walk, footsteps",))
def step_carpet(r, i):
    def blow():
        return burst(0.2, r, [(60, 200, -2, 0.004, 0.09), (200, 600, -4, 0.003, 0.07), (600, 2000, -12, 0.004, 0.05), (2000, 6000, -21, 0.006, 0.05)], 0.5)
    scuff = burst(0.26, r, [(400, 1500, -12, 0.05, 0.26), (1500, 6000, -12, 0.05, 0.28)], 0.8, 300)
    return apply(_roll(r, 0.4, blow(), blow(), scuff), _shoe(r), hp(50), lp(7000))


@sound("step_gravel", "step", "footstep on gravel, earth and rubble", 8, tags=("Walk, footsteps", "Crunch"))
def step_gravel(r, i):
    n = samples(0.6)
    d = r.uniform(0.95, 1.15)
    press = points(n, (0, 0), (0.02 * d, 0.8), (0.07 * d, 1.0), (0.14 * d, 0.35), (0.20 * d, 0.7), (0.29 * d, 0.5), (0.36 * d, 0.12), (0.44, 0))
    # The weight comes in jerks: stones hold, then give way together.
    jerk = np.clip(drift(n, r, 45) * 1.5 - 0.25, 0, 1) ** 1.8
    x = 0.5 * grit(n, r, press * (0.25 + jerk) * 4200, 1500, 8500, (0.3, 2.0), 2.4)
    x += 0.8 * grit(n, r, press * (0.25 + jerk) * 1100, 500, 2600, (0.8, 4.5), 2.2)
    for low, high, g in ((150, 500, 0.22), (500, 1600, 0.24), (1600, 5000, 0.13), (5000, 11000, 0.05)):
        band = apply(r.normal(0, 1, n), hp(low, 4), lp(high, 4))
        x += g * band / band.std() * press * (0.15 + jerk) * (0.3 + 0.7 * drift(n, r, 160))
    add(x, burst(0.12, r, [(60, 220, -14, 0.004, 0.08)], 0.3), 0.01)
    return apply(x, colour(r, 10), hp(70), lp(12000))


@sound("step_water", "step", "footstep in a puddle or a wet cellar", 6, tags=("Splash, splatter", "Walk, footsteps"))
def step_water(r, i):
    x = silence(0.7)
    for at, g in ((0.004, 1.0), (0.13, 0.7)):
        add(x, burst(0.3, r, [(90, 300, -8, 0.002, 0.10), (300, 1000, -6, 0.004, 0.16), (1000, 3500, -4, 0.010, 0.24), (3500, 9000, -6, 0.014, 0.26), (9000, 15000, -12, 0.016, 0.22)], 0.85, 220), at, g)
        for k in range(60):
            f = 600 * 6 ** r.uniform(0, 1)
            add(x, bubble(f, r, r.uniform(0.05, 0.3), r.uniform(0.008, 0.04)), at + abs(r.normal(0.03, 0.09)), 0.16 * g * r.uniform(0.1, 1) ** 2)
    return apply(x, hp(70), lp(14000))


def _cloth(r, seconds, slope=-3):
    n = samples(seconds)
    rub = np.clip(drift(n, r, 16) * 1.3 - 0.2, 0, 1) ** 1.5 * (0.4 + 0.6 * drift(n, r, 130))
    x = 0.12 * noise(n, r, slope, 250, 9000) * rub + 0.5 * grit(n, r, 1500 * rub, 900, 6000, (0.2, 1.2), 2.0)
    return apply(x, colour(r, 8, 400, 6000, 5), lp(8000)) * swell(n, seconds * 0.35, seconds * 0.5)


@sound("jump", "step", "the person jumps: a push and cloth", 4, tags=("Rustle", "Walk, footsteps"))
def jump(r, i):
    x = silence(0.45)
    add(x, burst(0.16, r, [(80, 300, -8, 0.006, 0.08), (300, 1000, -9, 0.01, 0.09), (1000, 4000, -8, 0.015, 0.1), (4000, 10000, -14, 0.015, 0.09)], 0.8, 380), 0)
    add(x, _cloth(r, 0.36), 0.03, 0.5)
    return apply(x, hp(60))


@sound("land", "step", "the person lands", 4, level=-4.0, loud=-20.0, tags=("Walk, footsteps", "Thump, thud"))
def land(r, i):
    x = silence(0.7)
    for at, g in ((0.0, 1.0), (r.uniform(0.018, 0.04), 0.8)):
        add(x, burst(0.3, r, [(45, 140, 1, 0.003, 0.14), (140, 450, -1, 0.002, 0.11), (450, 1600, -2, 0.001, 0.09), (1600, 5500, -6, 0.0008, 0.07), (5500, 12000, -14, 0.0006, 0.05)], 0.5), at, g)
    n = samples(0.35)
    add(x, grit(n, r, 900 * decay(n, 0.35), 1500, 7500, (0.3, 1.8), 2.4), 0.01, 0.8)
    add(x, _cloth(r, 0.4), 0.0, 0.5)
    return apply(x, _shoe(r), hp(40), lp(12000))


@sound("cloth", "touch", "clothes when someone moves, stands up or turns", 5, level=-14.0, tags=("Rustle",))
def cloth(r, i):
    return _cloth(r, r.uniform(0.4, 0.8))


# --- the crowbar ------------------------------------------------------------------------------------------------------------

group("Crowbar")


def _crowbar(r, t60=0.5, soft=0.12):
    """60 cm of hexagonal steel, held at one end: bending in two planes that are not quite alike, twist, and the claw."""
    f = 452 * (1 + r.normal(0, 0.004))
    modes = []
    for k, ratio in enumerate((1, 2.756, 5.404, 8.933, 13.344, 18.638, 24.8, 31.9)):
        for s in (0, 0.013):
            modes.append((f * ratio * (1 + s), t60 / (1 + 0.28 * k), (0.25, 0.8, 1.0, 0.95, 0.8, 0.6, 0.45, 0.3)[k] * r.uniform(0.4, 1.0), r.uniform(0, 1.5)))
    for g in (2650, 3120, 5310, 7480, 9900):
        modes.append((g * r.uniform(0.98, 1.02), t60 * 0.35, 0.45 * r.uniform(0.3, 1.0), r.uniform(0, 1.5)))
    return hit(samples(t60 * 1.4), modes, soft, r, 0.4)


def _whoosh(r, seconds, low, high, peak_at=0.5):
    n = samples(seconds)
    t = np.arange(n) / n
    v = np.exp(-0.5 * ((t - peak_at) / 0.19) ** 2)
    f0 = low * (high / low) ** v
    at = np.arange(n) / SR
    air = moving(noise(n, r, -2), lambda f, s: resonance(f, np.interp(s, at, f0), 0.6) + 0.35 * resonance(f, np.interp(s, at, f0 * 3.1), 0.9))
    return air * v ** 2.4 * swell(n, 0.02, 0.05)


@sound("crowbar_swing", "touch", "the crowbar cuts the air", 5, level=-8.0, tags=("Whoosh, swoosh, swish",))
def crowbar_swing(r, i):
    x = unit(_whoosh(r, 0.42 * r.uniform(0.9, 1.15), 190, r.uniform(700, 900), 0.45))
    add(x, _cloth(r, 0.3), 0.02, 0.25)
    return apply(x, hp(130), lp(9000))


@sound("crowbar_hit_stone", "blow", "the crowbar hits masonry", 6, tags=("Clang", "Hammer"))
def crowbar_hit_stone(r, i):
    x = silence(1.0)
    add(x, _crowbar(r, 0.34, 0.09), 0, 3.0)
    add(x, burst(0.3, r, [(80, 300, -6, 0.001, 0.09), (300, 1000, -3, 0.0005, 0.1), (1000, 3500, 0, 0.0003, 0.1), (3500, 9000, 0, 0.0003, 0.08), (9000, 16000, -6, 0.0002, 0.05)], 0.6), 0, 0.8)
    m = samples(0.75)  # chips fly, then fall
    add(x, grit(m, r, points(m, (0, 900), (0.05, 420), (0.25, 170), (0.6, 18), (0.75, 0)), 1400, 9000, (0.2, 1.5), 2.8), 0.01, 1.3)
    return apply(x, colour(r, 10), hp(80), lp(15000))


@sound("crowbar_hit_metal", "blow", "the crowbar hits steel", 6, tags=("Clang", "Hammer", "Ding"))
def crowbar_hit_metal(r, i):
    x = silence(1.6)
    size = (1, r.uniform(0.5, 0.75))
    # Sheet steel has so many modes that it sizzles rather than sings.
    add(x, hit(samples(1.4), plate(r, r.uniform(105, 150), 64, 0.8, size, 0.3, spread=0.04), 0.07, r, 0.9), 0, 1.6)
    add(x, _crowbar(r, 0.5, 0.07), 0, 3)
    add(x, burst(0.4, r, [(90, 400, -9, 0.001, 0.12), (400, 1400, -5, 0.0004, 0.16), (1400, 5000, -2, 0.0003, 0.17), (5000, 15000, 0, 0.0002, 0.12)], 0.5), 0, 0.75)
    for k in range(r.integers(1, 4)):  # it chatters before the hand has it again
        at = 0.05 + 0.035 * k + r.uniform(0, 0.02)
        add(x, _crowbar(r, 0.2, 0.07), at, 2.0 * 0.6 ** k)
        add(x, burst(0.08, r, [(1400, 5000, -8, 0.0003, 0.05), (5000, 14000, -6, 0.0002, 0.04)], 0.4), at, 0.5 * 0.6 ** k)
    return apply(x, hp(80), lp(16000))


@sound("crowbar_hit_wood", "blow", "the crowbar hits wood", 6, tags=("Wood", "Chop", "Thump, thud"))
def crowbar_hit_wood(r, i):
    x = silence(0.8)
    k = r.uniform(0.9, 1.12)
    crate = [(f * k * (1 + r.normal(0, 0.04)), t, a * r.uniform(0.5, 1)) for f, t, a in
             ((118, 0.12, 1.0), (163, 0.1, 0.9), (207, 0.1, 1.0), (268, 0.09, 0.9), (331, 0.08, 0.9), (418, 0.07, 0.8), (505, 0.06, 0.7), (760, 0.04, 0.6), (1130, 0.03, 0.5), (1720, 0.02, 0.4))]
    add(x, hit(samples(0.3), crate, 0.6, r, 0.7), 0, 4)
    add(x, burst(0.35, r, [(70, 260, -4, 0.002, 0.11), (260, 800, -2, 0.001, 0.1), (800, 2600, -2, 0.0005, 0.08), (2600, 7000, -5, 0.0004, 0.06), (7000, 14000, -11, 0.0003, 0.045)], 0.6), 0, 1.0)
    add(x, _crowbar(r, 0.12, 0.2), 0, 1.6)
    n = samples(0.3)  # fibres give way
    add(x, grit(n, r, 1800 * decay(n, 0.2), 700, 7000, (0.4, 3.0), 2.4), 0.003, 0.9)
    return apply(x, colour(r, 10, 200, 6000), hp(65), lp(13000))


@sound("crowbar_hit_glass", "blow", "the crowbar hits glass that holds", 4, tags=("Glass", "Clang", "Chink, clink"))
def crowbar_hit_glass(r, i):
    x = silence(1.0)
    add(x, hit(samples(0.8), [(f * r.uniform(0.98, 1.02), t, a, r.uniform(0, 1.5)) for f, t, a in ((910, 0.3, 0.4), (1740, 0.28, 0.6), (2240, 0.25, 0.6), (2830, 0.25, 0.8), (3560, 0.2, 0.8), (4210, 0.2, 0.9), (5030, 0.16, 0.8), (5930, 0.13, 0.8), (6810, 0.11, 0.7), (7700, 0.1, 0.6), (9300, 0.07, 0.5), (11200, 0.05, 0.4))], 0.07, r, 0.5), 0, 6)
    add(x, _crowbar(r, 0.2, 0.09), 0, 2.5)
    add(x, burst(0.2, r, [(200, 900, -14, 0.0005, 0.05), (900, 4000, -7, 0.0003, 0.05), (4000, 14000, -2, 0.0002, 0.05)], 0.4), 0, 0.7)
    n = samples(0.4)
    add(x, grit(n, r, 420 * decay(n, 0.4), 3500, 12000, (1, 6), 2.4), 0.004, 0.8)
    return apply(x, hp(180), lp(16000))


@sound("crowbar_draw", "touch", "the crowbar comes to hand", 3, tags=("Clang", "Scrape"))
def crowbar_draw(r, i):
    x = silence(0.8)
    n = samples(0.26)
    slide = np.clip(drift(n, r, 60) * 1.4 - 0.3, 0, 1) * swell(n, 0.06, 0.08)
    scrape = 0.3 * noise(n, r, 1, 700, 12000) * slide + grit(n, r, 3000 * slide, 1200, 9000, (0.2, 1.2), 1.8)
    add(x, conv(scrape, _crowbar(r, 0.04, 0.07))[:samples(0.4)], 0.0, 0.2)
    add(x, scrape, 0, 0.7)
    add(x, _crowbar(r, 0.22, 0.25), 0.24, 3.0)
    add(x, _cloth(r, 0.4), 0, 1.0)
    add(x, burst(0.12, r, [(110, 400, -6, 0.002, 0.06), (400, 1500, -8, 0.002, 0.05), (1500, 6000, -14, 0.002, 0.04)], 0.5), 0.25)  # the palm
    return apply(x, hp(100), lp(12000))


@sound("crowbar_stow", "touch", "the crowbar goes back to the belt", 3, tags=("Rustle", "Clang"))
def crowbar_stow(r, i):
    x = silence(0.6)
    add(x, _cloth(r, 0.4), 0, 1.4)
    add(x, _crowbar(r, 0.1, 0.4), 0.17, 2.2)
    add(x, burst(0.15, r, [(90, 350, -3, 0.003, 0.07), (350, 1300, -5, 0.003, 0.06), (1300, 6000, -12, 0.002, 0.05)], 0.6), 0.18)
    return apply(x, hp(80), lp(10000))


group("Hands")


def click(r, seconds, low, body, snap=1.0, thud=1.0, bright=1.0):
    """A small mechanism: a hard snap of a few partials, and the case that answers. low: the case in Hz."""
    n = samples(seconds)
    x = burst(seconds, r, [(low * 0.7, low * 2, -8 + 6 * np.log2(max(thud, 0.05)), 0.0006, seconds * 0.55), (low * 2, low * 6, -4, 0.0003, seconds * 0.4), (max(low * 6, 1800), 7000, -3 + 6 * np.log2(max(bright, 0.05)), 0.0002, seconds * 0.22), (7000, 15000, -9 + 6 * np.log2(max(bright, 0.05)), 0.0002, seconds * 0.15)], 0.4, 500)
    modes = [(low * k * r.uniform(0.97, 1.03), seconds * 0.6 / k ** 0.4, r.uniform(0.4, 1.0) / k ** 0.3, r.uniform(0, 1.5)) for k in body]
    add(x, hit(n, modes, 0.12, r, 0.5), 0, 1.6 * snap)
    return x


@sound("flashlight", "touch", "the lamp's slide switch", 3, tags=("Clicking", "Tick"))
def flashlight(r, i):
    x = silence(0.2)
    n = samples(0.04)
    add(x, noise(n, r, 0, 1500, 9000) * swell(n, 0.02, 0.01) * 0.08, 0)
    add(x, click(r, 0.05, 620, (1, 2.3, 4.6, 7.5), 0.6, 0.5), 0.004, 0.35)
    add(x, click(r, 0.06, 540, (1, 3.2, 6.1, 10.2), 1.0, 0.8), 0.038, 1.0)
    return apply(x, hp(200))


@sound("button", "touch", "a heavy push button, on the lift and the wall panels", 4, level=-4.0, tags=("Clicking", "Tick"))
def button(r, i):
    x = silence(0.4)
    add(x, click(r, 0.09, 240, (1, 2.3, 5.2, 11.2), 0.7, 1.2, 0.9), 0.0, 1.0)
    add(x, click(r, 0.03, 900, (3.4, 5.1), 1.0, 0.2, 1.2), 0.012, 0.4)
    add(x, click(r, 0.08, 270, (1, 2.4, 5.6), 0.6, 1.0, 0.7), r.uniform(0.11, 0.14), 0.45)
    return apply(x, hp(130), lp(13000))


@sound("chair_creak", "touch", "a desk chair takes a new weight", 5, level=-12.0, tags=("Creak", "Squeak"))
def chair_creak(r, i):
    s = r.uniform(0.35, 0.8)
    x = silence(s + 0.1)
    add(x, _creak(r, s, r.uniform(520, 800), r.uniform(0.9, 1.5)) * (0.15 + 0.85 * drift(samples(s), r, 9)) ** 1.5, 0, 0.6)
    add(x, _cloth(r, s), 0, 0.12)
    return apply(x, hp(180), lp(8000))


@sound("chair_roll", "touch", "castors over stone", 3, level=-10.0, tags=("Roll", "Skateboard"))
def chair_roll(r, i):
    s = r.uniform(0.8, 1.1)
    n = samples(s)
    v = swell(n, s * 0.35, s * 0.5)
    rattle = 0.8 * grit(n, r, 900 * v, 300, 5000, (0.2, 1.5), 2.2)
    x = apply(noise(n, r, -2, 60, 11000) * 0.22 * (0.25 + 0.75 * drift(n, r, 90) ** 1.5) * v + rattle, colour(r, 14, 150, 6000, 8))
    for k in range(5):  # joints between the flagstones
        add(x, burst(0.05, r, [(150, 700, -6, 0.0006, 0.04), (700, 4000, -6, 0.0004, 0.03)], 0.4), s * (0.2 + 0.13 * k) + r.uniform(0, 0.03), 0.5)
    return apply(x, hp(90), lp(9000))


@sound("paper", "touch", "a sheet is turned or put down", 6, level=-12.0, tags=("Rustle", "Crumpling, crinkling", "Crunch"))
def paper(r, i):
    s = r.uniform(0.35, 0.75)
    n = samples(s)
    move = np.clip(drift(n, r, 13) * 1.4 - 0.25, 0, 1) ** 1.6 * swell(n, s * 0.2, s * 0.3)
    x = 0.10 * noise(n, r, 0, 700, 15000) * move * (0.3 + 0.7 * drift(n, r, 220))
    x += grit(n, r, 1300 * move, 900, 10000, (0.15, 1.2), 2.6) * 1.2
    # The sheet itself is a loose drum.
    x += 0.05 * apply(r.normal(0, 1, n), hp(200, 4), lp(900, 4)) * move * drift(n, r, 60) * 6
    return apply(x, colour(r, 14, 500, 10000, 6), hp(250), lp(14000))


@sound("mug", "touch", "a mug is put down", 4, level=-10.0, tags=("Chink, clink", "Dishes, pots, and pans", "Thump, thud"))
def mug(r, i):
    k = r.uniform(0.94, 1.06)
    x = silence(0.5)
    cup = [(f * k, t, a * r.uniform(0.5, 1), r.uniform(0, 1.5)) for f, t, a in ((1510, 0.08, 0.6), (2190, 0.08, 0.9), (2890, 0.06, 0.9), (3650, 0.05, 0.9), (4470, 0.04, 0.7), (5400, 0.035, 0.6), (7100, 0.02, 0.5))]
    for at, g in ((0, 1.0), (r.uniform(0.045, 0.08), 0.5), (r.uniform(0.1, 0.13), 0.2)):
        add(x, hit(samples(0.15), cup, 0.12, r, 0.6), at, 0.6 * g)
        add(x, burst(0.14, r, [(120, 420, -5, 0.0015, 0.07), (420, 1500, -6, 0.0008, 0.05), (1500, 6000, -6, 0.0004, 0.03), (6000, 13000, -13, 0.0003, 0.02)], 0.5), at, g)
    return apply(x, hp(130), lp(14000))


@sound("keys", "touch", "a bunch of keys", 3, level=-14.0, tags=("Keys jangling", "Jingle, tinkle"))
def keys(r, i):
    x = silence(1.0)
    shake = [0.12, 0.3, 0.42, 0.6]
    for k in range(70):
        at = shake[r.integers(0, 4)] + r.normal(0, 0.045)
        add(x, hit(samples(0.12), bar(r, r.uniform(2600, 8800), r.uniform(0.012, 0.05), 0.9), 0.05, r, 0.8), max(0, at), r.uniform(0.05, 1) ** 2.2)
        if k % 2:
            add(x, burst(0.02, r, [(3000, 9000, -13, 0.0002, 0.015), (9000, 17000, -8, 0.0002, 0.02)], 0.3), max(0, at), r.uniform(0.1, 1) ** 2)
    return apply(x, hp(1200), lp(17000)) * swell(samples(1.0), 0.01, 0.3)


@sound("clap", "touch", "one clap of someone's hands", 6, level=-4.0, tags=("Clapping", "Hands"))
def clap(r, i):
    return clap_of(r, r.uniform(780, 1300))


def clap_of(r, f):
    """Two palms close over a pocket of air; the fingers come a moment later."""
    x = silence(0.22)
    for at, g in ((0.0, 1.0), (abs(r.normal(0.004, 0.002)), 0.6), (abs(r.normal(0.009, 0.004)), 0.35)):
        n = samples(0.18)
        air = noise(n, r, -1.0, 250, 15000) * (0.85 * decay(n, r.uniform(0.028, 0.05)) + 0.15 * decay(n, 0.16))
        add(x, apply(air, both(gain(1.0, bp(f, 1.3)), gain(0.7, bp(f * 2.2 * r.uniform(0.9, 1.1), 1.2)), gain(0.25, hp(3500)))), at, g)
    return unit(x)
