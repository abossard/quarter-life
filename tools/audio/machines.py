"""What runs in the keep: machines, fans, tapes, the reactor, the orrery, drones, beacons."""
from desk import _spit, relay
from doors import _chain, clunk, motor, steam
from dsp import *
from feet import click
from registry import group, sound

group("Machines")


def whole(f, n):
    """The nearest frequency that fits a whole number of times into the loop."""
    return np.round(f * n / SR) * SR / n


def hum(n, r, parts, base=60.0, wob=0.12):
    """Transformers and ballasts: a row of harmonics that breathe."""
    t = np.arange(n) / SR
    b = whole(base, n)
    return sum(a * np.sin(TAU * b * h * t + r.uniform(0, 6)) * (1 - wob + wob * drift(n, r, 1.5)) for h, a in parts)


def fan(n, r, turns, blades, size=1.0, tone=1.0, wrap=True):
    """Air pushed by blades: broad noise that follows the housing, and a soft tone at every passing blade."""
    f = whole(turns * blades, n)
    t = np.arange(n) / SR
    ph = TAU * f * t
    spin = TAU * whole(turns, n) * t
    air = noise(n, r, -4, 40, 9000)
    duct = 340 / size
    air = apply(air, peak(duct, 7, 1.0), peak(duct * 2.6, 5, 1.4), lp(4200 / size ** 0.5), colour(r, 8, 100, 4000, 4), wrap=wrap)
    chop = 1 + 0.22 * np.cos(ph) + 0.10 * np.cos(spin + 1)
    row = sum(a * np.sin(k * ph + r.uniform(0, 6)) for k, a in ((1, 1.0), (2, 0.55), (3, 0.3), (4, 0.2), (5, 0.1)))
    return air / air.std() * chop * 0.34 + 0.15 * tone * row * (0.8 + 0.2 * drift(n, r, 2))


@sound("machine_hum", "hum", "the machine at a station while its process runs", 1, loop=True, level=-6.0, tags=("Mechanical fan", "Hum", "Mechanisms", "Electric motor", "Engine", "Mains hum"))
def machine_hum(r, i):
    n = samples(8.0)
    x = 0.7 * fan(n, r, 24, 7, 0.5) + 0.5 * motor(n, r, 0.97 + 0.03 * drift(n, r, 1), 30, 19, wrap=True)
    x += 0.22 * hum(n, r, ((1, 0.8), (2, 1.0), (3, 0.4), (4, 0.5), (6, 0.25)))
    for k in range(16):
        add(x, relay(r, 0.25 * r.uniform(0.3, 1)), r.uniform(0, 8), 1, True)
    return apply(x, hp(40), wrap=True)


@sound("machine_start", "door", "a station's machine spins up", 1, level=-10.0, tags=("Electric motor", "Mechanisms", "Engine starting", "Clicking"))
def machine_start(r, i):
    n = samples(3.0)
    v = points(n, (0, 0), (0.1, 0), (1.6, 0.85), (2.6, 1.0), (3.0, 1.0))
    x = np.zeros(n)
    add(x, click(r, 0.1, 230, (1, 2.4, 4.8), 1, 1.3), 0.0, 0.9)
    add(x, clunk(r, 0.4, 0.5, 0.5, 1.3, 190), 0.08, 0.5)
    x += 1.0 * motor(n, r, v, 30, 19) + 0.7 * fan(n, r, 24, 7, 0.5, 0.0, False) * v ** 2
    return apply(x * swell(n, 0.002, 0.7), hp(50))


@sound("machine_stop", "door", "a station's machine runs down", 1, level=-10.0, tags=("Electric motor", "Mechanisms", "Clicking"))
def machine_stop(r, i):
    n = samples(3.4)
    t = np.arange(n) / SR
    v = np.exp(-t / 1.3) * points(n, (0, 1), (2.4, 0.8), (3.2, 0))
    x = 1.0 * motor(n, r, v, 62, 11) + 0.8 * fan(n, r, 24, 7, 0.5, 0.0, False) * v ** 2
    add(x, click(r, 0.1, 230, (1, 2.4, 4.8), 1, 1.3), 0.0, 0.9)
    for k in range(3):  # the last turns grate
        add(x, _scrape(r, 0.16), 2.2 + 0.3 * k, 0.25 - 0.06 * k)
    return apply(x, hp(60))


@sound("server_room", "engine", "racks full of fans, close", 1, loop=True, level=-10.0, tags=("Mechanical fan", "Hum", "Air conditioning", "White noise", "Mechanisms"))
def server_room(r, i):
    n = samples(9.0)
    x = np.zeros(n)
    for turns, blades, size, g in ((48, 5, 0.35, 0.8), (51, 5, 0.33, 0.7), (33, 7, 0.6, 0.8), (22, 7, 1.0, 0.8)):
        x += g * fan(n, r, turns, blades, size, 1.3)
    x += 0.55 * hum(n, r, ((1, 0.6), (2, 1.0), (4, 0.5), (6, 0.4), (8, 0.2), (10, 0.15), (14, 0.08)))
    for k in range(7):  # an old disk seeks
        at = r.uniform(0, 9)
        for j in range(r.integers(3, 9)):
            add(x, burst(0.02, r, [(500, 2200, -14, 0.0006, 0.012), (2200, 6000, -17, 0.0004, 0.008)], 0.4), at + j * r.uniform(0.02, 0.05), 1, True)
    return apply(x, hp(45), wrap=True)


@sound("fan_small", "hum", "a desk fan or the fan of a rack", 1, loop=True, level=-12.0, tags=("Mechanical fan", "Hum", "White noise"))
def fan_small(r, i):
    n = samples(6.0)
    return apply(fan(n, r, 23, 4, 0.55, 1.4) + 0.10 * hum(n, r, ((2, 1.0), (4, 0.4))), hp(60), wrap=True)


@sound("fan_big", "engine", "a ventilation shaft fan, taller than a person", 1, loop=True, level=-8.0, tags=("Mechanical fan", "Hum", "Air conditioning", "Vehicle", "Rumble", "Engine"))
def fan_big(r, i):
    n = samples(9.0)
    f = whole(2.0, n)
    t = np.arange(n) / SR
    chop = 0.55 + 0.45 * np.clip(np.cos(TAU * f * 5 / 2 * t), -1, 1) ** 3
    air = apply(noise(n, r, -4, 30, 6000), peak(95, 9, 1.4), peak(240, 6, 1.5), peak(610, 4, 2), wrap=True)
    x = air / air.std() * chop + 0.35 * motor(n, r, np.ones(n), 24, 23, wrap=True) + 0.2 * hum(n, r, ((1, 1), (2, 1), (4, 0.3)))
    for k in range(int(round(f * n / SR))):  # one blade is bent
        add(x, burst(0.12, r, [(80, 300, -10, 0.01, 0.08), (300, 1500, -18, 0.01, 0.06)], 0.4), k / f + 0.1, 0.8, True)
    return apply(x, hp(28), wrap=True)


@sound("tape_reels", "engine", "a tape drive: reels start and stop in fits, vacuum columns sigh", 1, loop=True, level=-10.0, tags=("Mechanisms", "Electric motor", "Mechanical fan", "Clicking", "Sewing machine"))
def tape_reels(r, i):
    n = samples(12.0)
    speed = np.zeros(n)
    x = np.zeros(n)
    at = 0.3
    while at < 11.0:
        d = r.choice([0.12, 0.2, 0.35, 0.9])
        a, b = samples(at), samples(at + d)
        speed[a:b] = r.uniform(0.6, 1.0)
        add(x, relay(r, 0.6), at, 1, True)
        add(x, click(r, 0.05, 340, (1, 2.4, 4.7), 0.8, 1.2), at + 0.004, 0.6, True)
        add(x, relay(r, 0.35), at + d, 1, True)
        at += d + r.choice([0.06, 0.1, 0.25, 0.6]) * r.uniform(0.8, 1.2)
    k = samples(0.18)
    env = decay(k, 0.5)
    speed = conv(speed, env / env.sum(), wrap=True)
    x += 1.1 * motor(n, r, speed, 78, 7) * np.clip(speed * 3, 0, 1)
    air = apply(noise(n, r, -2, 200, 9000), peak(780, 8, 2), wrap=True)
    x += air / air.std() * (0.02 + 0.08 * speed)
    x += 0.05 * fan(n, r, 40, 5, 0.4, 1.5) + 0.05 * hum(n, r, ((2, 1.0), (4, 0.4)))
    return apply(x, hp(60), wrap=True)


@sound("tape_seek", "touch", "the reels spin to another place", 2, loud=-21.0, level=-10.0, tags=("Electric motor", "Mechanisms", "Whoosh, swoosh, swish", "Rewind"))
def tape_seek(r, i):
    s = r.uniform(1.2, 1.8)
    n = samples(s + 0.4)
    v = points(n, (0, 0), (0.05, 0), (0.45, 1), (s - 0.25, 1.1), (s, 0))
    x = 1.0 * motor(n, r, v, 145, 6)
    x += 0.17 * noise(n, r, -1, 500, 12000) * v * (0.6 + 0.4 * np.maximum(0, np.sin(TAU * np.cumsum(9 * v) / SR)))
    for at in (0.02, s):
        add(x, click(r, 0.07, 300, (1, 2.4, 4.7), 1, 1.4), at, 0.9)
    return apply(x, hp(90))


@sound("steam_burst", "door", "a pipe lets off steam", 4, level=-8.0, tags=("Steam", "Hiss", "Spray", "Air brake"))
def steam_burst(r, i):
    s = r.uniform(0.9, 2.2)
    n = samples(s + 0.5)
    env = points(n, (0, 0), (0.02, 0.5), (0.06, 1), (s * 0.5, 0.62), (s, 0.0)) ** 1.3
    x = 0.5 * steam(n, r, env, r.uniform(1100, 1900))
    add(x, click(r, 0.09, 380, (1, 2.4, 4.9), 1, 1.0), 0.0, 0.5)
    x += 0.05 * apply(r.normal(0, 1, n), hp(150), lp(700)) * env
    return x


@sound("steam_hiss", "hum", "a valve that never quite closes", 1, loop=True, level=-16.0, tags=("Steam", "Hiss", "White noise", "Spray"))
def steam_hiss(r, i):
    n = samples(6.0)
    return 0.4 * steam(n, r, 0.75 + 0.25 * drift(n, r, 2), 1700, wrap=True)


@sound("core_hum", "engine", "the caged reactor core: a slow swell, twice in four seconds", 1, loop=True, level=-6.0, tags=("Hum", "Rumble", "Throbbing", "Synthesizer", "Vibration"))
def core_hum(r, i):
    n = samples(4.0)
    t = np.arange(n) / SR
    breath = 0.5 - 0.5 * np.cos(TAU * 0.5 * t)
    x = np.zeros(n)
    for f, a, d in ((55, 0.8, 0), (82.5, 0.5, 0.2), (110.25, 0.6, 0.35), (165, 0.5, 0.5), (220.5, 0.45, 0.6), (330.25, 0.28, 0.7), (495, 0.12, 0.8)):
        x += a * np.sin(TAU * f * t + 1.4 * np.sin(TAU * 0.5 * t + d) + r.uniform(0, 6)) * (0.35 + 0.65 * breath ** 1.5)
    glow = moving(noise(n, r, -3, 100, 9000), lambda f, at: resonance(f, 700 + 1500 * (0.5 - 0.5 * np.cos(TAU * 0.5 * at)), 0.45), wrap=True)
    x += 0.55 * glow / glow.std() * (0.05 + 0.25 * breath ** 2)
    x += 0.35 * _tick_field(n, r, 22 * (0.2 + breath ** 2))
    return apply(x, hp(35), wrap=True)


def _tick_field(n, r, rate):
    return grit(n, r, rate, 2500, 9000, (0.2, 0.9), 1.6, wrap=True)


@sound("geiger", "hum", "a counter that finds something", 1, loop=True, level=-16.0, loud=-32.0, tags=("Crackle", "Clicking", "Static", "Tick"))
def geiger(r, i):
    n = samples(8.0)
    x = np.zeros(n)
    tick = [apply(burst(0.02, r, [(900, 3500, 0, 0.0001, 0.005), (3500, 9000, -4, 0.0001, 0.003)], 0.3), bp(2400, 0.8)) for _ in range(6)]
    rate = 5 + 16 * drift(n, r, 0.6) ** 3
    at = np.searchsorted(np.cumsum(rate) / rate.sum(), r.uniform(0, 1, r.poisson(rate.sum() / SR)))
    for a in at:
        add(x, tick[r.integers(0, 6)], a / SR, r.uniform(0.8, 1.0), True)
    return x


@sound("orrery", "engine", "brass planets on their arms: gears, ratchets, a tired bearing", 1, loop=True, level=-10.0, tags=("Mechanisms", "Gears", "Ratchet, pawl", "Tick-tock", "Clock", "Sewing machine"))
def orrery(r, i):
    n = samples(12.0)
    x = np.zeros(n)
    for count, f, g, d in ((120, 2350, 0.30, 0.02), (72, 1480, 0.42, 0.03), (36, 890, 0.7, 0.05), (12, 520, 1.2, 0.08)):
        for k in range(count):  # each wheel has its own tooth count and one tooth that is worn
            loud = g * r.uniform(0.5, 1.0) * (1.6 if k % 12 == 5 else 1.0)
            at = 12.0 * k / count + r.normal(0, 0.003)
            add(x, hit(samples(d * 1.6), bar(r, f, d, 0.8, 0.5, 0.02), 0.18, r, 0.6), at, 1.6 * loud, True)
            add(x, burst(0.025, r, [(f * 0.6, f * 2, -14, 0.0005, 0.018), (f * 2, 11000, -14, 0.0003, 0.01)], 0.5), at, loud, True)
    x += 0.30 * motor(n, r, 0.9 + 0.1 * drift(n, r, 1), 18, 31, wrap=True)
    from feet import _creak
    for at in (2.2, 7.9):
        add(x, _creak(r, 1.3, 640, 0.6), at, 0.10, True)
    add(x, hit(samples(2.0), bell(r, 1046, 1.6, 0.6), 0.2, r), 5.0, 0.5, True)  # a planet passes
    return apply(x, hp(50), wrap=True)


@sound("telescope", "engine", "the dome and the telescope turn by a degree", 2, loud=-24.0, level=-10.0, tags=("Electric motor", "Mechanisms", "Hum"))
def telescope(r, i):
    s = r.uniform(2.5, 3.5)
    n = samples(s + 0.6)
    v = points(n, (0, 0), (0.05, 0), (0.7, 1), (s - 0.5, 0.95), (s, 0))
    x = motor(n, r, v, 39, 27) + 0.22 * apply(r.normal(0, 1, n), hp(50), lp(500)) * v
    add(x, clunk(r, 0.5, 0.6, 0.5, 1, 130), 0.0, 0.5)
    add(x, clunk(r, 0.5, 0.8, 0.6, 0.9, 110), s, 0.7)
    return apply(x, hp(35))


@sound("crane", "engine", "the crane of the foundry moves its load", 2, loud=-22.0, level=-8.0, tags=("Mechanisms", "Electric motor", "Rattle", "Chain", "Vehicle"))
def crane(r, i):
    s = r.uniform(3.0, 4.2)
    n = samples(s + 0.8)
    v = points(n, (0, 0), (0.1, 0), (0.6, 1), (s - 0.3, 1), (s, 0))
    x = 1.2 * motor(n, r, v, 44, 21) + 0.4 * _chain(n, r, 11 * v) + 0.2 * apply(r.normal(0, 1, n), hp(60), lp(600)) * v * drift(n, r, 12)
    add(x, clunk(r, 0.8, 1.2, 0.8, 0.9, 85), 0.05, 0.8)
    add(x, clunk(r, 0.8, 1.3, 1.0, 0.9, 75), s, 1.0)
    return apply(x, hp(32))


@sound("grinder", "engine", "a bench grinder bites into steel", 2, loud=-21.0, level=-10.0, tags=("Power tool", "Drill", "Filing (rasp)", "Tools", "Sawing"))
def grinder(r, i):
    s = r.uniform(1.6, 2.6)
    n = samples(s + 0.6)
    bite = points(n, (0, 0), (0.12, 0.8), (0.3, 1), (s - 0.2, 0.9), (s, 0))
    load = bite * (0.8 + 0.2 * drift(n, r, 5))
    ph = TAU * np.cumsum(297 * (1 - 0.10 * load)) / SR
    spin = swell(n, 0.1, 0.4)
    x = 0.16 * sum(np.sin(k * ph + r.uniform(0, 6)) / k ** 0.7 for k in range(1, 12)) * spin
    x += 0.05 * apply(noise(n, r, -2, 200, 8000), bp(900, 0.8)) * spin
    # Steel under the stone: a broad tear, and a few modes that howl and drift as the edge heats up.
    tear = apply(noise(n, r, 0, 900, 16000), peak(3300, 8, 1.2), colour(r, 12, 900, 9000, 5))
    x += 0.42 * tear / tear.std() * load * (0.9 + 0.1 * np.sin(ph / 6))
    for f, g in ((2380, 0.16), (3710, 0.20), (5260, 0.13), (7900, 0.07)):
        howl = np.sin(TAU * np.cumsum(f * (1 + 0.012 * drift(n, r, 3) + 0.004 * drift(n, r, 40))) / SR)
        x += g * howl * load * drift(n, r, 14) ** 1.3
    x += 0.5 * _spit(n, r, 500 * bite)
    return apply(x, hp(120), lp(15000))


@sound("weld", "engine", "an arc welder: a bright tear in the air", 2, loud=-21.0, level=-10.0, tags=("Sizzle", "Electricity", "Crackle", "Buzz", "Static"))
def weld(r, i):
    s = r.uniform(1.4, 2.6)
    n = samples(s + 0.3)
    t = np.arange(n) / SR
    on = points(n, (0, 0), (0.01, 1), (s - 0.05, 0.9), (s, 0)) * np.clip(drift(n, r, 18) * 3 - 0.2, 0.1, 1)
    arc = apply(r.normal(0, 1, n), hp(500), lp(13000), peak(1800, 6, 0.8)) * (0.25 + 0.75 * np.abs(np.sin(TAU * 60 * t)) ** 1.5)
    x = 0.5 * arc / arc.std() * on + 0.25 * np.tanh(3 * np.sin(TAU * 120 * t)) * on
    x += 1.4 * grit(n, r, 900 * on, 1200, 9000, (0.2, 1.4), 2.2)
    return apply(x, hp(90))


@sound("pump", "engine", "a pump somewhere under the floor", 1, loop=True, level=-12.0, tags=("Mechanisms", "Engine", "Throbbing", "Pump (liquid)", "Hum"))
def pump(r, i):
    n = samples(6.0)
    x = 0.5 * motor(n, r, np.ones(n), 24, 13, wrap=True)
    for k in range(10):
        at = 0.6 * k
        add(x, burst(0.5, r, [(45, 140, 0, 0.05, 0.25), (140, 500, -6, 0.06, 0.22), (500, 1600, -16, 0.08, 0.2)], 0.4), at, 0.9, True)
        add(x, click(r, 0.05, 260, (1, 2.4, 4.6), 0.7, 1.0), at + 0.31, 0.35, True)
        for j in range(5):
            add(x, bubble(r.uniform(250, 700), r, 0.2, r.uniform(0.02, 0.05)), at + 0.1 + r.uniform(0, 0.2), 0.12, True)
    return apply(x, hp(35), wrap=True)


group("Drones, beacons and alarms")


@sound("drone_hover", "hum", "a brass drone keeps its place in the air", 1, loop=True, level=-14.0, tags=("Buzz", "Bee, wasp, etc.", "Mosquito", "Hum", "Mechanical fan", "Insect"))
def drone_hover(r, i):
    n = samples(6.0)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for f in (118, 121, 124.5):  # three little rotors never agree
        w = whole(f, n)
        ph = TAU * w * t + 1.6 * np.sin(TAU * whole(0.7, n) * t + r.uniform(0, 6)) + 0.7 * np.sin(TAU * whole(2.3, n) * t + r.uniform(0, 6))
        x += sum(np.sin(k * ph + r.uniform(0, 6)) / k ** 0.85 for k in range(1, 18)) * (0.8 + 0.2 * drift(n, r, 5))
    x = apply(x, peak(720, 7, 1.5), peak(1700, 5, 2), lp(4200), hp(110), wrap=True)
    air = apply(noise(n, r, -1, 600, 11000), peak(2400, 5, 1), wrap=True)
    return x / x.std() + 0.22 * air / air.std() * (0.7 + 0.3 * drift(n, r, 8))


@sound("drone_out", "touch", "a drone hatches: a click, a chirp of its rotors", 2, loud=-22.0, level=-10.0, tags=("Buzz", "Whir", "Chirp, tweet", "Mechanisms"))
def drone_out(r, i):
    n = samples(1.1)
    v = points(n, (0, 0), (0.08, 0), (0.35, 1.15), (0.6, 1.0), (1.1, 0.95))
    ph = TAU * np.cumsum(150 * v + 1) / SR
    x = sum(np.sin(k * ph) / k ** 0.85 for k in range(1, 15)) * np.clip(v * 1.5, 0, 1) * swell(n, 0.02, 0.5)
    x = 0.22 * apply(x * (0.7 + 0.6 * drift(n, r, 60)), peak(720, 7, 1.5), peak(1700, 5, 2), lp(5000))
    wash = apply(noise(n, r, -1, 400, 9000), bp(1800, 0.7)) * v ** 1.5 * (0.6 + 0.4 * np.sin(ph)) * swell(n, 0.05, 0.5)
    x += 0.35 * wash / wash.std() * x.std()
    add(x, click(r, 0.05, 900, (1, 2.3, 4.1), 1, 0.5), 0.0, 0.9)
    add(x, hit(samples(0.5), bar(r, 1568 * (1.0, 1.335)[i], 0.14, 0.5), 0.15, r), 0.09, 0.3)
    return apply(x, hp(140))


@sound("drone_in", "touch", "a drone folds up and is gone", 2, loud=-22.0, level=-10.0, tags=("Buzz", "Whir", "Mechanisms", "Clicking"))
def drone_in(r, i):
    n = samples(1.0)
    v = points(n, (0, 1), (0.3, 1.1), (0.75, 0.15), (0.85, 0))
    ph = TAU * np.cumsum(140 * v + 1) / SR
    x = sum(np.sin(k * ph) / k ** 0.85 for k in range(1, 15)) * np.clip(v * 1.5, 0, 1) * swell(n, 0.08, 0.1)
    x = 0.25 * apply(x, peak(720, 7, 1.5), peak(1700, 5, 2), lp(5000))
    add(x, click(r, 0.06, 700, (1, 2.3, 4.1), 1, 0.7), 0.82, 0.9)
    return apply(x, hp(140))


@sound("beacon_sweep", "hum", "the motor of a turning beacon, one turn in two seconds", 1, loop=True, level=-12.0, tags=("Electric motor", "Mechanisms", "Hum", "Whir"))
def beacon_sweep(r, i):
    n = samples(4.0)
    x = 0.8 * motor(n, r, np.ones(n), 52, 11, wrap=True)
    t = np.arange(n) / SR
    side = 0.5 + 0.5 * np.cos(TAU * 0.5 * t)
    air = moving(noise(n, r, -2, 200, 8000), lambda f, at: resonance(f, 650 + 900 * (0.5 + 0.5 * np.cos(TAU * 0.5 * at)), 0.5), wrap=True)
    x += 0.30 * air / air.std() * side ** 3
    for k in range(2):
        add(x, click(r, 0.05, 420, (1, 2.3, 4.6), 0.8, 0.8), 2.0 * k + 1.1, 0.4, True)
        add(x, _scrape(r, 0.25), 2.0 * k + 0.5, 0.10, True)
    return apply(x, hp(80), wrap=True)


def _scrape(r, seconds):
    n = samples(seconds)
    x = apply(noise(n, r, 0, 700, 9000), peak(2300, 14, 7), peak(3900, 12, 8))
    return x / x.std() * swell(n, seconds * 0.4, seconds * 0.5) * (0.5 + 0.5 * drift(n, r, 70))


@sound("klaxon", "alarm", "the door klaxon: a motor drives a steel diaphragm", 1, loop=True, level=-8.0, tags=("Buzzer", "Alarm", "Siren", "Air horn, truck horn", "Vehicle horn, car horn, honking", "Foghorn"))
def klaxon(r, i):
    n = samples(2.4)
    x = np.zeros(n)
    for k in range(2):
        m = samples(1.05)
        v = points(m, (0, 0.35), (0.10, 0.92), (0.2, 1), (0.72, 0.99), (0.92, 0.55), (1.05, 0.3))
        ph = TAU * np.cumsum(236 * v) / SR
        # Teeth strike the button of the diaphragm: a pulse train, not a sine.
        beat = np.maximum(0, np.sin(ph)) ** 7 - 0.18
        beat = apply(beat, both(gain(1.0, bp(720, 2.2)), gain(1.0, bp(1450, 2.5)), gain(0.7, bp(2300, 2.5)), gain(0.4, bp(3600, 2)), gain(0.4, bp(300, 1))))
        rasp = 1 + 0.25 * drift(m, r, 90)
        env = points(m, (0, 0), (0.03, 0.8), (0.12, 1), (0.75, 1), (0.98, 0.12), (1.05, 0))
        add(x, drive(unit(beat) * rasp, 1.8) * env, 1.2 * k + 0.01, 1, True)
        add(x, motor(m, r, v, 118, 2) * env, 1.2 * k + 0.01, 0.5, True)
    return apply(x, hp(180), lp(8500), wrap=True)


@sound("alarm_error", "alarm", "a station has failed: an electric buzzer, three short, with its plate", 1, level=-8.0, tags=("Buzzer", "Alarm", "Buzz"))
def alarm_error(r, i):
    x = silence(1.5)
    for k, d in enumerate((0.16, 0.16, 0.42)):
        m = samples(d + 0.12)
        t = np.arange(m) / SR
        ph = TAU * 322 * t + 0.4 * np.sin(TAU * 60 * t)
        reed = np.maximum(0, np.sin(ph)) ** 11 - 0.22 + 0.6 * np.maximum(0, np.sin(ph * 1.334 + 1)) ** 13
        reed = apply(reed, both(gain(0.5, bp(640, 1.5)), gain(1.0, bp(1900, 1.6)), gain(1.0, bp(3100, 1.6)), gain(0.6, bp(5200, 1.5))))
        env = points(m, (0, 0), (0.008, 1), (d, 0.92), (d + 0.02, 0.1), (d + 0.1, 0))
        add(x, drive(unit(reed) * (1 + 0.2 * drift(m, r, 70)), 1.6) * env, 0.01 + (0.0, 0.25, 0.5)[k], 0.8)
        add(x, relay(r), (0.0, 0.25, 0.5)[k], 0.5)
    return apply(x, hp(350), lp(9000))


@sound("sonar", "chime", "the big map finds something: one ping in a deep tank", 2, level=-14.0, tags=("Sonar", "Ping", "Echo"))
def sonar(r, i):
    n = samples(3.0)
    f = (988, 740)[i]
    t = np.arange(n) / SR
    x = np.sin(TAU * f * t + 0.6 * np.sin(TAU * f * 1.003 * t)) * decay(n, 1.1) * np.clip(t / 0.004, 0, 1)
    x += 0.3 * np.sin(TAU * f * 2.01 * t) * decay(n, 0.5)
    h = room(r, (14, 9, 30), 2.4, 0.15, 0.02, 1.0, stereo=False)
    return apply(conv(x, h)[:samples(3.6)], bp(f, 1.2), hp(300)) * swell(samples(3.6), 0.001, 1.0)


@sound("morse", "touch", "someone keys morse in the next room", 4, level=-18.0, loud=-24.0, tags=("Beep, bleep", "Telegraph", "Radio"))
def morse(r, i):
    """TUI, OS, QL and 73, at 20 words a minute, through a receiver that is not quite on the station."""
    text = (("-", "..-", ".."), ("---", "..."), ("--.-", ".-.."), ("--...", "...--"))[i]
    unit_s = 0.06
    x = silence(3.4)
    at = 0.05
    f = r.uniform(640, 760)
    for letter in text:
        for c in letter:
            d = unit_s * (3 if c == "-" else 1) * r.uniform(0.93, 1.07)
            m = samples(d)
            t = np.arange(m) / SR
            add(x, np.sin(TAU * f * t + 0.3 * np.sin(TAU * 60 * t)) * swell(m, 0.005, 0.006), at)
            at += d + unit_s
        at += unit_s * 2
    n = len(x)
    x += 0.10 * noise(n, r, -2, 200, 5000) * points(n, (0, 0), (0.02, 1), (at, 1), (at + 0.1, 0))
    return apply(x, hp(350, 4), lp(2600, 4))[:samples(at + 0.15)]


@sound("radio_static", "hum", "a receiver between two stations", 1, loop=True, level=-18.0, tags=("Static", "Radio", "White noise", "Noise"))
def radio_static(r, i):
    n = samples(8.0)
    t = np.arange(n) / SR
    fade = 0.5 + 0.5 * drift(n, r, 1.5)
    x = noise(n, r, -1, 200, 6000) * fade
    sweep = moving(noise(n, r, -1, 200, 6000), lambda f, at: resonance(f, 700 * 4 ** (0.5 + 0.5 * np.sin(TAU * at / 8.0)), 0.12), wrap=True)
    x += 1.2 * sweep / sweep.std() * drift(n, r, 2) ** 2
    x += 0.12 * np.sin(TAU * np.cumsum(whole(1000, n) + 0 * t) / SR + 12 * np.sin(TAU * 0.25 * t)) * drift(n, r, 1) ** 2
    x += 2.5 * grit(n, r, 14, 500, 5000, (0.2, 1.5), 2.4, wrap=True)
    return apply(x, hp(300, 4), lp(4500, 4), wrap=True)
