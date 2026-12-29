"""What stands on the desks: keyboards, mice, teletypes, tubes, relays."""
from dsp import *
from doors import clunk, motor
from feet import click
from registry import group, sound

group("Keyboards and terminals")


def _keyboard(name):
    """One keyboard: every key has its own voice, the big ones are lower. Buckling springs over a steel plate."""
    r = rng("keyboard/" + name)
    return [{"case": r.uniform(260, 420), "clack": r.uniform(1500, 2600), "spring": r.uniform(3200, 5200), "g": r.uniform(0.7, 1.0)} for _ in range(30)] + [{"case": 170, "clack": 1050, "spring": 2500, "g": 1.25}, {"case": 200, "clack": 1250, "spring": 2900, "g": 1.2}]


def key(r, k, hard=1.0):
    """Down: the spring snaps, the cap hits the plate. Up: a lighter clack after the finger."""
    x = silence(0.26)
    g = k["g"] * hard
    snap = r.uniform(0.004, 0.009)
    add(x, burst(0.03, r, [(2200, 6000, -8, 0.0002, 0.010), (6000, 13000, -14, 0.0002, 0.006)], 0.3), 0, 0.8 * g)
    add(x, burst(0.09, r, [(110, 350, -9, 0.0015, 0.06), (350, 1100, -7, 0.0008, 0.05), (1100, 3000, -3, 0.0004, 0.035), (3000, 7000, -4, 0.0003, 0.028), (7000, 14000, -13, 0.0002, 0.016)], 0.5), snap, g)
    add(x, hit(samples(0.07), [(k["case"], 0.05, 0.6), (k["clack"], 0.02, 0.8), (k["clack"] * 1.9, 0.014, 0.5)], 0.3, r, 0.6), snap, 1.2 * g)
    add(x, hit(samples(0.12), [(k["spring"], 0.07, 1), (k["spring"] * 1.31, 0.05, 0.6)], 0.1, r), 0.0, 0.10 * g)
    up = snap + r.uniform(0.06, 0.12)
    add(x, burst(0.06, r, [(300, 1200, -13, 0.0006, 0.035), (1200, 4000, -8, 0.0003, 0.025), (4000, 11000, -11, 0.0002, 0.016)], 0.5), up, 0.55 * g)
    return x


def _type(r, seconds, pace, board="desk"):
    """Someone types: words in bursts, a thought between them, a line and Return. pace: seconds between two keys."""
    keys = _keyboard(board)
    x = silence(seconds)
    at = 0.1
    while at < seconds - 0.25:
        line = r.integers(3, 8)
        for w in range(line):
            for _ in range(int(np.clip(r.normal(4.6, 2.2), 1, 10))):
                add(x, key(r, keys[r.integers(0, 30)], r.uniform(0.55, 1.0)), at, 1, True)
                at += max(0.045, pace * r.lognormal(0, 0.32))
                if at > seconds - 0.25:
                    return x
            add(x, key(r, keys[30], r.uniform(0.7, 1.0)), at, 1, True)
            at += pace * r.uniform(0.9, 1.7) + (r.uniform(0.15, 0.6) if r.uniform() < 0.25 else 0)
            if at > seconds - 0.25:
                return x
        add(x, key(r, keys[31], 1.1), at, 1.1, True)
        at += r.uniform(0.35, 1.0) + pace * 2
    return x


@sound("typing_slow", "hum", "typing with two fingers", 1, loop=True, loud=-27.0, level=-9.0, tags=("Computer keyboard", "Typing", "Typewriter"))
def typing_slow(r, i):
    return apply(_type(r, 12.0, 0.30, "slow"), hp(120), wrap=True)


@sound("typing", "hum", "typing at a normal pace", 1, loop=True, loud=-26.0, level=-9.0, tags=("Computer keyboard", "Typing", "Typewriter"))
def typing(r, i):
    return apply(_type(r, 14.0, 0.17), hp(120), wrap=True)


@sound("typing_fast", "hum", "an agent in full flow", 1, loop=True, loud=-25.0, level=-9.0, tags=("Computer keyboard", "Typing", "Typewriter"))
def typing_fast(r, i):
    return apply(_type(r, 12.0, 0.098, "fast"), hp(120), wrap=True)


@sound("key", "touch", "one key", 8, level=-12.0, tags=("Computer keyboard", "Typing", "Clicking"))
def key_one(r, i):
    return apply(key(r, _keyboard("desk")[(i * 7) % 30]), hp(120))


@sound("key_return", "touch", "the Return key", 3, level=-10.0, tags=("Computer keyboard", "Typing", "Clicking"))
def key_return(r, i):
    return apply(key(r, _keyboard("desk")[31], 1.1), hp(110))


@sound("mouse_click", "touch", "a mouse button", 4, level=-16.0, tags=("Clicking", "Tick", "Mouse"))
def mouse_click(r, i):
    x = silence(0.2)
    add(x, click(r, 0.02, 1150, (1, 2.4, 3.9), 1.0, 0.4, 1.0), 0, 0.9)
    add(x, click(r, 0.018, 1350, (1, 2.5, 4.1), 1.0, 0.3, 1.0), r.uniform(0.07, 0.11), 0.6)
    return apply(x, hp(350))


def _print(r, x, at, g=1.0):
    """The type cylinder of a teletype strikes the platen."""
    add(x, burst(0.09, r, [(80, 260, -5, 0.002, 0.06), (260, 900, -2, 0.001, 0.05), (900, 3000, -2, 0.0005, 0.04), (3000, 8000, -5, 0.0003, 0.03), (8000, 14000, -14, 0.0002, 0.015)], 0.5), at, g, True)
    add(x, hit(samples(0.06), [(410, 0.03, 1), (1180, 0.025, 0.8), (2650, 0.015, 0.6)], 0.3, r, 0.6), at, 0.9 * g, True)
    add(x, click(r, 0.02, 1300, (1, 2.2), 0.8, 0.3), at + 0.034, 0.22 * g, True)


def _teletype(r, x, start, text, bell=False):
    """Ten characters a second, then the carriage runs home and the paper steps up."""
    at = start
    for c in text:
        if c != " ":
            _print(r, x, at + r.normal(0, 0.0015), r.uniform(0.75, 1.0))
        else:
            add(x, click(r, 0.03, 700, (1, 2.4), 0.8, 0.5), at, 0.3, True)
        at += 0.1
    if bell:
        add(x, hit(samples(0.7), bell_cup(r, 2350), 0.1, r), at, 0.5, True)
        at += 0.1
    n = samples(0.24)
    add(x, noise(n, r, -1, 400, 8000) * points(n, (0, 0.1), (0.2, 1), (0.23, 0)) * (0.3 + 0.7 * drift(n, r, 90)), at, 0.22, True)
    add(x, clunk(r, 0.25, 0.6, 0.4, 1.4, 240), at + 0.22, 0.8, True)
    add(x, click(r, 0.06, 330, (1, 2.4, 4.6)), at + 0.33, 0.7, True)
    return at + 0.42


def bell_cup(r, f):
    return [(f, 0.6, 1.0), (f * 2.61, 0.35, 0.7), (f * 4.7, 0.18, 0.4), (f * 1.004, 0.6, 0.5)]


@sound("teletype", "engine", "a teletype prints line after line", 1, loop=True, level=-10.0, tags=("Typewriter", "Printer", "Typing", "Mechanisms"))
def teletype(r, i):
    n = samples(9.0)
    x = np.zeros(n)
    at = 0.05
    for line, ding in (("DAEMON OK. 14 PANES", False), ("THE KETTLE IS ON", True), ("RELAY 4 SAYS HELLO", False)):
        at = _teletype(r, x, at, line, ding) + r.uniform(0.15, 0.4)
    x += 0.25 * motor(n, r, np.ones(n), 30, 21, wrap=True)
    return apply(x, hp(60), lp(12000), wrap=True)


@sound("teletype_line", "touch", "one short line on the teletype", 3, loud=-22.0, level=-8.0, tags=("Typewriter", "Printer", "Typing"))
def teletype_line(r, i):
    x = silence(2.4)
    _teletype(r, x, 0.02, ("TICK 25", "OK. NEXT", "SEE LOG 9")[i], i == 1)
    return apply(x, hp(60), lp(12000))


@sound("printer", "engine", "a dot matrix printer", 1, loop=True, level=-12.0, tags=("Printer", "Typewriter", "Mechanisms"))
def printer(r, i):
    """Nine needles draw a line in 0.7 s; the head turns round; the paper steps."""
    n = samples(6.0)
    x = np.zeros(n)
    rate = 1000
    skin = both(gain(1, bp(1150, 1.2)), gain(1.0, bp(2900, 1.4)), gain(0.6, bp(5200, 1.2)), gain(0.2, bp(420, 1)))
    for k in range(6):
        m = samples(0.72)
        pins = np.zeros(m)
        for p in range(3):
            at = (np.arange(int(0.72 * rate)) / rate * SR + r.normal(0, 1.5, int(0.72 * rate))).astype(int) % m
            text = np.clip(np.repeat(r.uniform(0, 1, 60), int(np.ceil(m / 60)))[:m] * 3 - 1, 0, 1)
            pins[at] += r.uniform(0.3, 1, len(at)) * text[at]
        add(x, apply(pins, skin) * swell(m, 0.01, 0.01), k * 1.0 + 0.05, 2.2, True)
        whine = samples(0.78)
        add(x, motor(whine, r, points(whine, (0, 0.2), (0.06, 1), (0.72, 1), (0.78, 0.1)), 96, 5), k + 0.02, 0.5, True)
        for j in range(3):
            add(x, click(r, 0.03, 420, (1, 2.4, 5), 0.8, 0.8), k + 0.82 + 0.035 * j, 0.5, True)
    return apply(x, hp(120), lp(11000), wrap=True)


@sound("tube_message", "touch", "a capsule arrives in the pneumatic post", 2, loud=-20.0, level=-6.0, tags=("Whoosh, swoosh, swish", "Thunk", "Air brake"))
def tube_message(r, i):
    n = samples(2.0)
    v = points(n, (0, 0), (0.9, 0.9), (1.25, 1.1), (1.32, 0))
    t = np.arange(n) / SR
    air = moving(noise(n, r, -1), lambda f, at: sum(resonance(f, 230 * k * (1 + 0.5 * np.interp(at, t, v)), 0.10) / k ** 0.5 for k in range(1, 9)) + 0.12)
    x = air / air.std() * v ** 1.6 * 0.4
    x += 0.4 * grit(n, r, 160 * v, 300, 3000, (0.4, 2), 2.0)
    add(x, clunk(r, 0.4, 0.8, 0.5, 1.2, 180), 1.3, 1.3)
    m = samples(0.5)
    add(x, noise(m, r, 1, 1500, 12000) * decay(m, 0.35), 1.33, 0.25)
    return apply(x, hp(70), lp(12000))


# --- tubes and lamps --------------------------------------------------------------------------------------------------------

group("Tubes, relays and lamps")


def _spit(n, r, rate):
    """High voltage looks for a way out."""
    return grit(n, r, rate, 2500, 13000, (0.1, 0.5), 2.2)


@sound("crt_on", "touch", "a tube warms up: switch, degauss, the whistle of the lines", 2, loud=-21.0, level=-8.0, tags=("Buzz", "Hum", "Mains hum", "Thunk", "Television"))
def crt_on(r, i):
    n = samples(1.8)
    t = np.arange(n) / SR
    x = np.zeros(n)
    add(x, click(r, 0.08, 260, (1, 2.4, 5.1, 9.5), 1.0, 1.4, 1.0), 0, 0.9)
    env = points(n, (0, 0), (0.03, 0), (0.05, 1), (0.25, 0.55), (0.7, 0.10), (1.2, 0))
    coil = sum(np.sin(TAU * 60 * h * t + r.uniform(0, 6)) * a for h, a in ((1, 0.7), (2, 1.0), (3, 0.5), (4, 0.6), (6, 0.4), (8, 0.3), (12, 0.2), (18, 0.12)))
    x += 0.42 * drive(coil * 0.6 * (0.75 + 0.5 * drift(n, r, 120)), 2.4) * env
    add(x, burst(0.3, r, [(50, 160, 0, 0.004, 0.14), (160, 700, -7, 0.003, 0.1)], 0.3), 0.045, 0.8)
    x += 1.1 * _spit(n, r, 1100 * points(n, (0, 0), (0.06, 1), (0.5, 0.35), (1.3, 0.03), (1.8, 0)))
    x += 0.012 * np.sin(TAU * 15734 * t) * points(n, (0, 0), (0.1, 0), (0.7, 1), (1.4, 1), (1.8, 0))
    x += 0.05 * noise(n, r, 1, 2000, 15000) * points(n, (0, 0), (0.08, 1), (0.8, 0.25), (1.6, 0))
    return apply(x, hp(40))


@sound("crt_off", "touch", "a tube goes dark: the picture falls into a dot", 2, loud=-22.0, level=-10.0, tags=("Clicking", "Thunk", "Static", "Television"))
def crt_off(r, i):
    n = samples(1.0)
    x = np.zeros(n)
    add(x, click(r, 0.08, 280, (1, 2.4, 5.1, 9.5), 1.0, 1.2, 1.0), 0, 1.0)
    add(x, burst(0.2, r, [(60, 200, -3, 0.003, 0.09), (200, 800, -9, 0.002, 0.07)], 0.3), 0.01, 0.8)
    t = np.arange(n) / SR
    f = 200 + 15500 * np.exp(-t / 0.05)
    x += 0.02 * tone(f, n) * decay(n, 0.22)
    x += 1.3 * _spit(n, r, 1500 * points(n, (0, 0), (0.01, 1), (0.12, 0.3), (0.5, 0.03), (0.9, 0)))
    return apply(x, hp(45))


@sound("crt_hum", "hum", "a tube that is on, close by", 1, loop=True, level=-20.0, tags=("Mains hum", "Hum", "Buzz", "Television"))
def crt_hum(r, i):
    n = samples(5.0)
    t = np.arange(n) / SR
    x = sum(a * np.sin(TAU * 60 * h * t + r.uniform(0, 6)) for h, a in ((1, 0.5), (2, 1.0), (3, 0.25), (4, 0.45), (6, 0.22), (8, 0.14), (10, 0.1), (14, 0.06)))
    x += 0.06 * noise(n, r, 0, 500, 12000) + 0.012 * np.sin(TAU * 15734 * t) + 0.5 * grit(n, r, 3, 3000, 11000, (0.1, 0.4), 2, wrap=True)
    return apply(x, hp(50), wrap=True)


def relay(r, g=1.0):
    """Armature, contacts that bounce, and the can around it."""
    x = silence(0.09)
    k = r.uniform(0.9, 1.12)
    add(x, click(r, 0.035, 520 * k, (1, 2.1, 4.4, 7.3), 1.0, 0.7, 1.0), 0, g)
    for j in range(3):
        add(x, burst(0.012, r, [(2500, 7000, -8, 0.0002, 0.006), (7000, 14000, -12, 0.0002, 0.004)], 0.3), 0.0025 + 0.0021 * j + r.uniform(0, 0.001), g * 0.6 ** j)
    return x


@sound("relay", "touch", "one relay", 6, level=-12.0, tags=("Clicking", "Tick", "Relay"))
def relay_one(r, i):
    return apply(relay(r), hp(180), lp(14000))


@sound("relay_bank", "hum", "a rack of relays works through its orders", 1, loop=True, level=-10.0, loud=-27.0, tags=("Mechanisms", "Clicking", "Tick", "Typewriter", "Rattle"))
def relay_bank(r, i):
    n = samples(10.0)
    x = np.zeros(n)
    at = 0.0
    while at < 9.8:
        if r.uniform() < 0.4:  # a selector steps through its row
            for _ in range(r.integers(4, 11)):
                add(x, relay(r, r.uniform(0.5, 0.9)), at, 1, True)
                at += 0.052 + r.normal(0, 0.002)
        else:
            add(x, relay(r, r.uniform(0.15, 1.0)), at, 1, True)
        at += r.exponential(0.16) + 0.02
    t = np.arange(n) / SR
    x += 0.012 * sum(np.sin(TAU * 60 * h * t) / h ** 0.5 for h in (2, 4, 6, 10))
    return apply(x, hp(90), lp(14000), wrap=True)


def _tube_light(n, r, rough=0.25, wrap=False):
    """The ballast of a fluorescent lamp: twice the mains, clipped hard by an old core."""
    t = np.arange(n) / SR
    base = np.sin(TAU * 60 * t)
    x = np.tanh(3.0 * base ** 3) + 0.7 * np.abs(base) ** 0.5 + 0.10 * np.sign(base) * np.abs(np.sin(TAU * 180 * t)) ** 3
    x = apply(x - x.mean(), hp(90), peak(480, 7, 1.5), peak(1320, 8, 2.5), peak(2760, 7, 3), shelf(5000, -10), wrap=wrap)
    arc = apply(r.normal(0, 1, n), hp(2500), lp(11000), wrap=wrap) * np.abs(base) ** 6
    return x * (1 - rough + rough * drift(n, r, 7)) + 0.10 * arc


@sound("fluoro_hum", "hum", "a fluorescent tube", 1, loop=True, level=-18.0, tags=("Mains hum", "Hum", "Buzz"))
def fluoro_hum(r, i):
    return _tube_light(samples(5.0), r, wrap=True)


@sound("fluoro_flicker", "touch", "a tube tries to start: glass pings, the arc catches and drops", 4, loud=-22.0, level=-10.0, tags=("Buzz", "Mains hum", "Electricity", "Clicking"))
def fluoro_flicker(r, i):
    n = samples(1.5)
    on = np.zeros(n)
    x = np.zeros(n)
    at = 0.02
    for k in range(r.integers(3, 6)):
        d = r.uniform(0.03, 0.16) if k < 4 else 0.3
        on[samples(at):samples(at + d)] = r.uniform(0.6, 1)
        add(x, hit(samples(0.2), [(2870, 0.12, 0.8), (4630, 0.1, 1.0), (7100, 0.06, 0.6), (9400, 0.04, 0.4)], 0.07, r, 0.4), at, 0.22 * r.uniform(0.5, 1))
        add(x, relay(r), at, 0.45)
        at += d + r.uniform(0.05, 0.25)
    on = conv(on, np.ones(60) / 60)[:n]
    x += 1.3 * _tube_light(n, r) * on + 0.7 * _spit(n, r, 1200 * on)
    return apply(x, hp(80))


@sound("neon_on", "touch", "a neon sign strikes and settles", 2, loud=-20.0, level=-7.0, tags=("Buzz", "Electricity", "Mains hum", "Hum"))
def neon_on(r, i):
    n = samples(2.6)
    # The same stutter as RoomPortal._flicker_on in game/level.
    steps, at, on = ((0.7, 0.05), (0.0, 0.12), (1.2, 0.04), (0.1, 0.2), (0.8, 0.06), (0.2, 0.09), (1.0, 0.2)), 0.0, np.zeros(n)
    x = np.zeros(n)
    for level, d in steps:
        on[samples(at):] = level
        if level > 0.5:
            add(x, relay(r), at, 0.6)
            add(x, burst(0.05, r, [(1500, 5000, -5, 0.0003, 0.03), (5000, 14000, -5, 0.0002, 0.02)], 0.7), at, 0.8 * level)
        at += d
    on = conv(on, np.ones(90) / 90)[:n] * points(n, (0, 1), (0.9, 0.9), (1.5, 0.5), (2.5, 0))
    x += 0.8 * _tube_light(n, r, 0.4) * on + 0.4 * _spit(n, r, 1400 * on)
    t = np.arange(n) / SR
    x += 0.35 * np.sin(TAU * 120 * t) * on
    return apply(x, hp(70))


@sound("neon_buzz", "hum", "a neon sign that is on", 1, loop=True, level=-20.0, tags=("Buzz", "Mains hum", "Hum", "Electricity"))
def neon_buzz(r, i):
    n = samples(6.0)
    x = _tube_light(n, r, 0.5, wrap=True) + 0.7 * grit(n, r, 40 * drift(n, r, 3) ** 3, 2500, 11000, (0.1, 0.5), 2, wrap=True)
    return apply(x, hp(100), wrap=True)


@sound("spark", "blow", "a short circuit", 5, level=-8.0, tags=("Electricity", "Crackle", "Sizzle", "Burst, pop"))
def spark(r, i):
    n = samples(0.9)
    x = np.zeros(n)
    add(x, burst(0.12, r, [(120, 600, -8, 0.0005, 0.05), (600, 2500, -2, 0.0002, 0.05), (2500, 8000, 0, 0.0002, 0.05), (8000, 16000, -3, 0.0002, 0.04)], 0.7, 700), 0)
    gate = np.zeros(n)
    at = 0.0
    while at < 0.45:  # the arc holds for parts of a mains cycle
        d = r.uniform(0.004, 0.03)
        gate[samples(at):samples(at + d)] = r.uniform(0.3, 1) * np.exp(-at / 0.22)
        at += d + r.uniform(0.002, 0.05)
    t = np.arange(n) / SR
    x += 0.55 * noise(n, r, 0.5, 900, 16000) * gate * np.abs(np.sin(TAU * 60 * t)) ** 2
    x += 1.2 * grit(n, r, points(n, (0, 2600), (0.12, 900), (0.5, 160), (0.9, 0)), 2500, 13000, (0.1, 0.8), 2.4)
    return apply(x, hp(140))


@sound("sparks", "hum", "sparks that do not stop: a broken station", 1, loop=True, level=-10.0, tags=("Crackle", "Electricity", "Sizzle"))
def sparks(r, i):
    n = samples(7.0)
    x = np.zeros(n)
    for k in range(9):
        add(x, spark(r, 0), r.uniform(0, 7), r.uniform(0.15, 1.0) ** 1.5, True)
    x += 0.5 * grit(n, r, 90 * drift(n, r, 2) ** 2, 2500, 12000, (0.1, 0.8), 2.4, wrap=True)
    return apply(x, hp(140), wrap=True)
