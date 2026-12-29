"""What the manager and build mode sound like, and the small signals on the desks."""
from bells import _strike, vibe
from desk import _tube_light, relay
from doors import clunk, grind, motor
from dsp import *
from feet import click
from registry import group, sound

group("Rooms that change, the manager, desks")


@sound("desk_bell", "chime", "a command has finished well: one ring of the bell on the desk", 2, level=-10.0, tags=("Ding", "Bell", "Bicycle bell", "Chime", "Ding-dong"))
def desk_bell(r, i):
    f = (2093, 2217)[i]
    k = rng("desk bell").uniform(0.985, 1.015, 8)
    modes = [(f * k[j] * q, t, a, r.uniform(0, 1)) for j, (q, t, a) in enumerate(((1.0, 1.5, 1.0), (1.004, 1.4, 0.6), (2.31, 0.8, 0.8), (2.33, 0.7, 0.4), (3.9, 0.35, 0.6), (5.6, 0.2, 0.4)))]
    x = hit(samples(1.7), modes, 0.05, r, 0.3)
    add(x, click(r, 0.05, 620, (1, 2.3, 4.6), 1, 1, 1), 0, 0.6)
    return apply(x, hp(300)) * swell(len(x), 0.0004, 0.8)


@sound("desk_thud", "blow", "a command has failed: a dull thud on the desk", 2, level=-8.0, loud=-19.0, tags=("Thump, thud", "Knock", "Thunk", "Wood"))
def desk_thud(r, i):
    x = burst(0.5, r, [(55, 160, 1, 0.003, 0.16), (160, 480, 0, 0.002, 0.11), (480, 1500, -10, 0.001, 0.05), (1500, 5000, -20, 0.0006, 0.025)], 0.5)
    x += hit(len(x), [(96, 0.18, 0.6), (171, 0.12, 0.6), (263, 0.08, 0.4), (410, 0.05, 0.3)], 1.6, r, 0.3)
    for k in range(4):  # the pens in the mug
        add(x, click(r, 0.03, r.uniform(1800, 3000), (1, 1.9, 3.1), 0.8, 0.3, 1), 0.02 + 0.03 * k + r.uniform(0, 0.02), 0.08)
    return apply(x, hp(45), lp(7000))


@sound("room_change", "door", "a room becomes another one while the light is out: breakers drop, stones turn, breakers return", 1, level=-4.0, tags=("Rumble", "Mechanisms", "Thunk", "Clicking", "Thump, thud", "Gears"))
def room_change(r, i):
    n = samples(4.4)
    x = np.zeros(n)
    for k in range(3):
        add(x, clunk(r, 0.7, 1.0, 0.7, 1.1, 90), 0.02 + 0.13 * k, 0.9 - 0.15 * k)
        add(x, relay(r, 1.0), 0.02 + 0.13 * k, 0.5)
    m = samples(2.6)
    v = points(m, (0, 0), (0.3, 0.8), (1.6, 1), (2.45, 0.7), (2.5, 0))
    add(x, grind(m, r, v), 0.45, 0.8)
    gears = motor(m, r, v, 40, 9)
    add(x, gears / gears.std() * swell(m, 0.2, 0.2), 0.45, 0.10)
    for k in range(9):  # shelves, pipes, panes: everything finds its place
        add(x, clunk(r, 0.4, r.uniform(0.3, 0.8), 0.7, r.uniform(1.0, 1.8), r.uniform(120, 340)), r.uniform(0.6, 2.7), r.uniform(0.2, 0.5))
    add(x, clunk(r, 1.2, 1.8, 0.8, 0.8, 55), 2.95, 1.2)
    for k in range(3):
        add(x, relay(r, 1.0), 3.12 + 0.11 * k, 0.8)
    q = samples(1.0)
    add(x, _tube_light(q, r, 0.5) * points(q, (0, 0), (0.02, 1), (0.3, 0.5), (0.95, 0)), 3.2, 0.5)
    return apply(x, hp(28))


@sound("prop_place", "door", "something is put down in a room", 4, level=-8.0, loud=-21.0, tags=("Thump, thud", "Thunk", "Wood", "Door"))
def prop_place(r, i):
    x = silence(0.8)
    low = (120, 95, 150, 180)[i]
    add(x, clunk(r, 0.6, r.uniform(0.7, 1.2), 0.5, 0.8, low), 0.0, 1.0)
    add(x, burst(0.3, r, [(90, 300, 0, 0.002, 0.10), (300, 1200, -4, 0.001, 0.07), (1200, 5000, -10, 0.0006, 0.04)], 0.6), r.uniform(0.05, 0.09), 0.6)  # the other foot
    m = samples(0.2)
    add(x, grit(m, r, 500 * decay(m, 0.2), 1200, 7000, (0.2, 1.2), 2.4), 0.06, 0.4)
    return apply(x, hp(45), lp(9000))


@sound("prop_remove", "door", "something is lifted out of a room", 3, level=-9.0, loud=-22.0, tags=("Scrape", "Wood", "Whoosh, swoosh, swish", "Rustle"))
def prop_remove(r, i):
    s = r.uniform(0.35, 0.5)
    n = samples(s + 0.35)
    x = grind(n, r, points(n, (0, 0), (0.05, 0.9), (s, 0.7), (s + 0.03, 0)), 0.7, 0.8)
    x /= x.std() * 5
    m = samples(0.45)
    air = moving(noise(m, r, -2), lambda f, t: resonance(f, 380 + 900 * t / 0.45, 0.6))
    add(x, air / air.std() * swell(m, 0.18, 0.25), s * 0.6, 0.14)
    return apply(x, hp(70), lp(9000))


def _squelch(n, r, env):
    """The rush of an open radio channel."""
    y = apply(noise(n, r, 0, 350, 3600), bp(1700, 0.8), hp(400), lp(3400))
    return y / y.std() * env


@sound("radio_in", "ui", "the manager comes on the air: a key, a breath of static", 2, loud=-25.0, tags=("Radio", "Static", "Clicking", "White noise"))
def radio_in(r, i):
    n = samples(0.42)
    x = _squelch(n, r, points(n, (0, 0), (0.012, 1), (0.10, 0.55), (0.32, 0.4), (0.36, 0.03), (0.42, 0))) * 0.25
    add(x, click(r, 0.05, 700, (1, 2.4, 4.2), 1, 1, 0.8), 0, 0.8)
    return x


@sound("radio_out", "ui", "and leaves it", 2, loud=-25.0, tags=("Radio", "Static", "Clicking", "White noise"))
def radio_out(r, i):
    n = samples(0.30)
    x = _squelch(n, r, points(n, (0, 0.05), (0.03, 0.1), (0.05, 1), (0.17, 0.75), (0.2, 0.02), (0.3, 0))) * 0.25
    add(x, click(r, 0.05, 520, (1, 2.4, 4.2), 1, 1, 0.8), 0.19, 0.9)
    return x
