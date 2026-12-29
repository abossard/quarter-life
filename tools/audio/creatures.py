"""What lives here besides the agents."""
from desk import relay
from dsp import *
from registry import group, sound

group("Creatures and sleepers")


@sound("rat_squeak", "creature", "a rat has an opinion", 5, tags=("Mouse", "Squeak", "Rodents, rats, mice", "Squeal", "Chirp, tweet"))
def rat_squeak(r, i):
    x = silence(0.9)
    at = 0.0
    for k in range(r.integers(1, 5)):
        d = r.uniform(0.025, 0.09)
        n = samples(d)
        u = np.linspace(0, 1, n)
        top = r.uniform(4300, 6800)
        f = top * (1 - 0.32 * (u - r.uniform(0.25, 0.5)) ** 2 * 4 + 0.02 * np.sin(TAU * r.uniform(40, 70) * u * d))
        ph = TAU * np.cumsum(f) / SR
        voice = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.16 * np.sin(3 * ph) + 0.10 * noise(n, r, 0, 2000, 12000)
        add(x, voice * np.sin(np.pi * u) ** 0.7 * (0.75 + 0.25 * drift(n, r, 90)), at, r.uniform(0.5, 1))
        at += d + r.uniform(0.02, 0.16)
        if at > 0.7:
            break
    return apply(x, hp(2500))


@sound("rat_scurry", "creature", "small claws over stone, along the wall", 5, tags=("Mouse", "Patter", "Rodents, rats, mice", "Scratch"))
def rat_scurry(r, i):
    s = r.uniform(0.7, 1.6)
    n = samples(s + 0.1)
    x = np.zeros(n)
    at = 0.0
    while at < s:
        for foot in range(4):
            t = at + foot * 0.018 + r.normal(0, 0.003)
            m = samples(0.03)
            add(x, grit(m, r, 700 * decay(m, 0.03), 2600, 9000, (0.1, 0.8), 1.6), max(0, t), r.uniform(0.5, 1))
            add(x, burst(0.02, r, [(500, 1800, -22, 0.0006, 0.012), (1800, 6000, -19, 0.0003, 0.008)], 0.4), max(0, t), r.uniform(0.4, 1))
        at += r.uniform(0.075, 0.10) if r.uniform() < 0.93 else r.uniform(0.2, 0.35)
    return apply(x, hp(600), lp(12000)) * swell(n, 0.05, 0.2)


@sound("crickets", "hum", "crickets in the glasshouse and round the forecourt", 1, loop=True, level=-16.0, loud=-32.0, tags=("Cricket", "Insect", "Chirp, tweet"))
def crickets(r, i):
    n = samples(10.0)
    x = np.zeros(n)
    for who, (f, every, g) in enumerate(((4650, 0.62, 1.0), (4210, 0.77, 0.6), (5080, 0.71, 0.4), (4480, 0.91, 0.25))):
        count = int(round(10.0 / every))
        for k in range(count):
            if r.uniform() < 0.12:
                continue
            at = k * 10.0 / count + r.normal(0, 0.008)
            for p in range(3 + who % 2):  # one chirp is three or four strokes of the wing
                m = samples(0.016)
                t = np.arange(m) / SR
                stroke = np.sin(TAU * (f * t - 0.5 * f * 1.6 * t ** 2)) * np.sin(np.pi * np.arange(m) / m) ** 1.5
                add(x, stroke, at + p * 0.026, g * (0.7 + 0.15 * p), True)
    return x


@sound("moth", "creature", "a moth beats against a lamp", 3, level=-20.0, tags=("Insect", "Bee, wasp, etc.", "Tap", "Buzz"))
def moth(r, i):
    s = r.uniform(0.8, 1.6)
    n = samples(s)
    t = np.arange(n) / SR
    beat = np.maximum(0, np.sin(TAU * r.uniform(34, 46) * t + 2 * drift(n, r, 6))) ** 2
    x = 0.4 * apply(r.normal(0, 1, n), hp(250), lp(2600)) * beat * drift(n, r, 5) * swell(n, 0.1, 0.3)
    for k in range(r.integers(3, 8)):
        add(x, hit(samples(0.08), [(1900, 0.03, 1), (3300, 0.02, 0.7), (5200, 0.01, 0.5)], 0.2, r, 0.4), r.uniform(0, s - 0.1), r.uniform(0.3, 1))
    return apply(x, hp(200))


@sound("owl", "sky", "an owl on the battlements", 2, level=-16.0, tags=("Owl", "Hoot", "Bird"))
def owl(r, i):
    x = silence(3.0)
    f0 = (385, 352)[i]
    for at, d, g in ((0.0, 0.32, 0.7), (0.55, 0.14, 0.5), (0.78, 0.14, 0.5), (1.02, 0.62, 1.0)):
        n = samples(d)
        u = np.linspace(0, 1, n)
        ph = TAU * np.cumsum(f0 * (1 + 0.05 * np.sin(np.pi * u) - 0.03 * u) * (1 + 0.004 * drift(n, r, 25))) / SR
        breath = apply(r.normal(0, 1, n), bp(f0 * 1.1, 4))
        add(x, (np.sin(ph) + 0.10 * np.sin(2 * ph) + 0.05 * np.sin(3 * ph) + 0.45 * breath) * np.sin(np.pi * u) ** 0.6, at, g)
    return apply(conv(x, room(r, (50, 25, 70), 2.2, 0.15, 0.03, 1.2, stereo=False)), lp(2500))[:samples(4.2)] * swell(samples(4.2), 0.01, 1.2)


def _tract(x, formants):
    return apply(x, both(*[gain(a, bp(f, q)) for f, q, a in formants]))


@sound("snore", "hum", "somebody whose session is idle sleeps at the desk; three breaths", 3, loop=True, level=-14.0, tags=("Snoring", "Breathing", "Snort"))
def snore(r, i):
    """In: the soft palate flaps, 25 to 60 times a second, over a rush of air. Out: only the air."""
    period = (3.6, 4.1, 3.3)[i]
    n = samples(period * 3)
    x = np.zeros(n)
    low = (31, 52, 40)[i]
    for k in range(3):
        d = period * r.uniform(0.34, 0.42)
        m = samples(d)
        u = np.linspace(0, 1, m)
        flap = low * (1 + 0.35 * u) * (1 + 0.10 * drift(m, r, 6))
        ph = np.cumsum(flap) / SR
        pulse = (1 - (ph % 1.0)) ** (6 - 2 * drift(m, r, 5))
        air = r.normal(0, 1, m)
        src = air * (0.10 + pulse) + 1.6 * (pulse - pulse.mean())
        nose = _tract(src, ((230, 1.4, 1.0), (560, 2.2, 0.8), (1150, 2.5, 0.45), (2300, 2, 0.22)))
        add(x, nose * np.sin(np.pi * u ** 0.8) ** 0.8 * (1 if i != 1 else 0.7), k * period + r.uniform(0, 0.12), 1, True)
        o = samples(period * 0.36)
        v = np.linspace(0, 1, o)
        out = _tract(r.normal(0, 1, o), ((420, 1.2, 0.6), (1300, 1.4, 0.7), (2800, 1.3, 0.5)))
        add(x, out * v ** 0.4 * (1 - v) ** 1.6 * 2.2, k * period + d + 0.35, 0.22, True)
    return apply(x, hp(70), lp(6000), wrap=True)


@sound("breath_sleep", "hum", "quiet breath of a sleeper who does not snore", 2, loop=True, level=-20.0, tags=("Breathing", "Gasp", "Sigh", "Snoring"))
def breath_sleep(r, i):
    period = (4.4, 3.8)[i]
    n = samples(period * 3)
    x = np.zeros(n)
    for k in range(3):
        for start, d, g, f in ((0.0, 0.40, 1.0, 1.0), (0.47, 0.42, 0.75, 0.8)):
            m = samples(period * d)
            v = np.linspace(0, 1, m)
            air = _tract(r.normal(0, 1, m), ((520 * f, 1.0, 0.5), (1500 * f, 1.3, 0.8), (3600 * f, 1.0, 0.6)))
            shape = np.sin(np.pi * v ** (0.9 if f == 1 else 0.55)) ** 1.6
            add(x, air * shape * (0.85 + 0.15 * drift(m, r, 12)), (k + start) * period + r.uniform(0, 0.08), g, True)
    return apply(x, hp(200), lp(9000), wrap=True)


@sound("bat", "sky", "a bat leaves the rafters", 3, level=-18.0, tags=("Flap", "Bird flight, flapping wings", "Squeak"))
def bat(r, i):
    s = r.uniform(1.0, 1.6)
    x = silence(s + 0.2)
    at = 0.0
    while at < s:
        far = np.sin(np.pi * at / s)
        add(x, burst(0.07, r, [(120, 500, -6, 0.020, 0.045), (500, 2200, -7, 0.018, 0.04), (2200, 9000, -12, 0.015, 0.035)], 0.4), at, 0.2 + far)
        at += r.uniform(0.065, 0.09)
    n = samples(0.03)
    for k in range(3):
        add(x, tone(np.linspace(9000, 5200, n), n) * np.sin(np.pi * np.arange(n) / n), 0.2 + 0.13 * k, 0.05)
    return apply(x, hp(110))
