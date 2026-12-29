"""Water, fire, wind, weather, glass."""
from dsp import *
from feet import click
from registry import group, sound

group("Water, fire, air")


def _drop(r, f, deep=1.0):
    """The drop hits (a tick) and pulls a bubble under, which rings and climbs."""
    x = silence(0.35)
    add(x, burst(0.02, r, [(800, 4000, -20, 0.0004, 0.008), (4000, 11000, -22, 0.0002, 0.005)], 0.3), 0)
    at = r.uniform(0.008, 0.022)
    add(x, bubble(f, r, r.uniform(0.10, 0.28), r.uniform(0.05, 0.10) * deep), at, 0.7)
    if r.uniform() < 0.6:
        add(x, bubble(f * r.uniform(1.4, 2.2), r, r.uniform(0.1, 0.4), r.uniform(0.015, 0.04)), at + r.uniform(0.02, 0.06), 0.35)
    return x


@sound("drip", "touch", "a drop falls into a puddle", 8, level=-14.0, tags=("Drip", "Water", "Plop"))
def drip(r, i):
    return apply(_drop(r, 620 * 3.2 ** r.uniform(0, 1)), hp(300))


@sound("drip_deep", "sky", "a drop in a deep cistern, with its echo", 4, level=-14.0, tags=("Drip", "Water", "Plop", "Echo"))
def drip_deep(r, i):
    x = _drop(r, 560 * 2.4 ** r.uniform(0, 1), 0.8)
    h = room(r, (11, 7, 24), 2.8, 0.25, 0.02, 0.9, stereo=False)
    y = conv(x, h)[:samples(3.2)]
    return apply(y, hp(260), lp(7000)) * swell(len(y), 0.001, 1.2)


def _stream(n, r, rate, big=1.0, hiss=0.12):
    """Water is bubbles: hundreds a second, the big ones rare and low (van den Doel's model)."""
    x = np.zeros(n)
    count = r.poisson(rate * n / SR)
    f = 420 / big * (1 / r.uniform(0.02, 1, count)) ** 0.85
    flow = drift(n, r, 3)
    for k in range(count):
        at = r.uniform(0, n / SR)
        if f[k] < 7500:
            g = (700 / f[k]) ** 0.35 * r.uniform(0.15, 1) ** 1.6 * (0.55 + 0.45 * flow[int(at * SR) % n])
            add(x, bubble(f[k], r, r.uniform(0.02, 0.35), min(0.035, r.uniform(4, 9) / f[k])), at, g, True)
    air = noise(n, r, -2, 500, 9000)
    return x / (x.std() + 1e-9) + hiss * air * (0.7 + 0.3 * flow)


@sound("water_trickle", "engine", "a thin stream of water, a planter being filled, a leak", 1, loop=True, level=-12.0, tags=("Water", "Trickle, dribble", "Stream", "Water tap, faucet", "Liquid", "Pour"))
def water_trickle(r, i):
    return apply(_stream(samples(7.0), r, 520, 0.75, 0.5), hp(260), lp(11000), wrap=True)


@sound("water_run", "engine", "the moat, or a sluice", 1, loop=True, level=-10.0, tags=("Water", "Stream", "Waterfall", "Liquid", "Gurgling"))
def water_run(r, i):
    n = samples(9.0)
    x = _stream(n, r, 420, 1.7, 0.45) + 0.5 * _stream(n, r, 160, 3.0, 0.0)
    return apply(x, hp(120), lp(8000), wrap=True)


@sound("glass_bubbles", "engine", "liquid that boils in a tall glass column", 1, loop=True, level=-10.0, tags=("Boiling", "Gurgling", "Water", "Liquid", "Bubble"))
def glass_bubbles(r, i):
    n = samples(8.0)
    x = np.zeros(n)
    for k in range(26):  # chains of bubbles leave the same spot, each a bit smaller
        at, f = r.uniform(0, 8), 260 * 3.4 ** r.uniform(0, 1)
        for j in range(r.integers(2, 9)):
            add(x, bubble(f * (1 + 0.05 * j) * r.uniform(0.95, 1.05), r, r.uniform(0.15, 0.5), r.uniform(0.03, 0.07)), at, r.uniform(0.3, 1) * (400 / f) ** 0.4, True)
            at += r.uniform(0.035, 0.11)
    x += 0.25 * _stream(n, r, 60, 1.4, 0.05) * x.std()
    tube = both(gain(0.55, lambda zi: 1), gain(0.8, bp(590, 5)), gain(0.7, bp(1180, 6)), gain(0.5, bp(1790, 7)), gain(0.3, bp(2950, 6)))
    return apply(x, tube, hp(150), lp(8000), wrap=True)


@sound("glass_clink", "touch", "glass touches glass on a chemist's bench", 6, level=-14.0, tags=("Chink, clink", "Glass", "Ding"))
def glass_clink(r, i):
    f = 1450 * 2.1 ** r.uniform(0, 1)
    x = silence(0.9)
    for at, g in ((0, 1.0), (r.uniform(0.05, 0.12), 0.4)):
        rows = [(f * k * r.uniform(0.99, 1.01), t, a * r.uniform(0.5, 1), r.uniform(0, 1.5)) for k, t, a in ((1, 0.14, 0.6), (1.03, 0.12, 0.6), (1.9, 0.11, 0.7), (2.32, 0.11, 1.0), (3.4, 0.09, 0.8), (4.25, 0.08, 0.9), (6.63, 0.05, 0.7), (9.4, 0.03, 0.5))]
        add(x, hit(samples(0.7), rows, 0.06, r, 0.4), at, 3 * g)
        add(x, burst(0.03, r, [(1200, 4000, -14, 0.0002, 0.015), (4000, 15000, -7, 0.0002, 0.014)], 0.3), at, g)
    return apply(x, hp(500))


@sound("glass_break", "blow", "a flask breaks", 3, level=-8.0, tags=("Shatter", "Glass", "Breaking", "Smash, crash"))
def glass_break(r, i):
    x = silence(1.7)
    add(x, burst(0.2, r, [(300, 1200, -10, 0.0005, 0.06), (1200, 5000, -2, 0.0003, 0.09), (5000, 16000, 0, 0.0002, 0.11)], 0.8, 600), 0)
    for k in range(120):
        at = r.exponential(0.16) if k < 90 else r.uniform(0.2, 1.2)
        f = 2300 * 4.2 ** r.uniform(0, 1)
        rows = [(f, r.uniform(0.02, 0.14), 1.0), (f * r.uniform(1.4, 1.9), 0.05, 0.7), (f * r.uniform(2.1, 2.9), 0.03, 0.5)]
        add(x, hit(samples(0.15), rows, 0.05, r, 0.5), at, 0.9 * r.uniform(0.05, 1) ** 1.8 * np.exp(-at * 1.6))
    return apply(x, hp(350), lp(17000)) * swell(samples(1.7), 0.0005, 0.6)


def _fire(n, r, size=1.0, crack=1.0):
    """Flames flap at a few times a second, gas hisses out of the wood, and the wood splits."""
    flap = 0.35 + 0.65 * drift(n, r, 9 / size) ** 1.4
    roar = noise(n, r, -5, 28, 900) * flap + 0.5 * noise(n, r, -4, 60, 2500) * drift(n, r, 17)
    hiss = 0.10 * noise(n, r, -1, 1500, 12000) * drift(n, r, 4) ** 2
    x = 0.26 * roar * size + hiss
    pops = drift(n, r, 1.2) ** 2
    x += 1.6 * crack * grit(n, r, 26 * pops + 3, 900, 6500, (0.3, 2.2), 3.4, wrap=True)
    x += 0.6 * crack * grit(n, r, 130 * pops, 2000, 11000, (0.1, 0.8), 2.6, wrap=True)
    for k in range(int(n / SR * 1.1 * crack)):  # now and then a real crack, with the thump of the log
        at = r.uniform(0, n / SR)
        g = r.uniform(0.2, 1) ** 1.7
        add(x, burst(0.05, r, [(200, 900, -7, 0.0004, 0.025), (900, 4000, 0, 0.0002, 0.018), (4000, 13000, 0, 0.0001, 0.010)], 0.6, 900), at, 1.5 * g, True)
        for _ in range(r.integers(0, 5)):
            add(x, burst(0.02, r, [(1200, 5000, -4, 0.0002, 0.008), (5000, 14000, -4, 0.0001, 0.005)], 0.4), at + r.exponential(0.05), g * r.uniform(0.2, 0.7), True)
    return x


@sound("fire_crackle", "engine", "the hearth of the great hall", 1, loop=True, level=-8.0, loud=-25.0, tags=("Crackle", "Fire", "Campfire"))
def fire_crackle(r, i):
    return apply(_fire(samples(12.0), r), hp(30), lp(13000), wrap=True)


@sound("torch", "hum", "a torch on the wall", 1, loop=True, level=-14.0, tags=("Fire", "Crackle", "Wind", "Wind noise (microphone)"))
def torch(r, i):
    n = samples(8.0)
    x = _fire(n, r, 0.55, 0.35) + 0.5 * noise(n, r, -4, 90, 1600) * drift(n, r, 13) ** 1.5
    return apply(x, hp(60), lp(9000), wrap=True)


@sound("forge", "engine", "the forge: a bed of coal under a blower", 1, loop=True, level=-8.0, tags=("Fire", "Roar", "Crackle", "Rumble", "Vehicle", "Wind"))
def forge(r, i):
    n = samples(10.0)
    blow = 0.55 + 0.45 * np.sin(TAU * 0.3 * np.arange(n) / SR) ** 2
    x = 1.1 * _fire(n, r, 1.6, 0.5)
    gas = apply(noise(n, r, -3, 60, 5000), peak(190, 9, 1.2), peak(460, 6, 1.5), wrap=True)
    x += 0.8 * gas / gas.std() * blow * (0.7 + 0.3 * drift(n, r, 22))
    return apply(x, hp(30), lp(10000), wrap=True)


@sound("forge_hammer", "blow", "a smith's hammer on hot iron and the anvil", 6, level=-6.0, tags=("Hammer", "Clang", "Blacksmith", "Anvil", "Ding"))
def forge_hammer(r, i):
    k = rng("anvil").uniform(0.99, 1.01, 9) * (1 + r.normal(0, 0.001))
    ring = [(f * k[j], t, a * r.uniform(0.5, 1), r.uniform(0, 1.5)) for j, (f, t, a) in enumerate(((1130, 0.5, 0.35), (2210, 0.75, 0.7), (3480, 0.7, 1.0), (4350, 0.5, 0.9), (5290, 0.45, 0.8), (6720, 0.35, 0.7), (8410, 0.25, 0.6), (10300, 0.18, 0.4), (12700, 0.12, 0.3)))]
    x = silence(1.4)
    hot = i % 3 == 0
    for at, g in ((0.0, 1.0), (r.uniform(0.13, 0.17), 0.3 if i % 2 else 0.0)):
        if g == 0:
            continue
        add(x, hit(samples(1.1), ring, 0.10 if not hot else 0.25, r, 0.5), at, (5.5 if not hot else 3.0) * g)
        add(x, burst(0.3, r, [(60, 200, -3, 0.0015, 0.10), (200, 800, -5, 0.0008, 0.09), (800, 3000, -4, 0.0004, 0.07), (3000, 9000, -2, 0.0002, 0.06), (9000, 16000, -7, 0.0002, 0.04)], 0.6), at, g)
    n = samples(0.4)
    add(x, grit(n, r, 900 * decay(n, 0.3), 3000, 12000, (0.1, 0.6), 2.4), 0.003, 0.5)
    return apply(x, hp(60), lp(16000))


@sound("quench", "door", "hot iron goes into the water", 2, level=-8.0, tags=("Sizzle", "Hiss", "Steam", "Boiling", "Water"))
def quench(r, i):
    s = r.uniform(1.8, 2.6)
    n = samples(s)
    env = points(n, (0, 0), (0.03, 1), (0.4, 0.8), (s * 0.7, 0.25), (s, 0))
    boil = 0.3 + 0.7 * drift(n, r, 55) ** 1.5
    x = 0.6 * apply(noise(n, r, 0, 500, 15000), colour(r, 10, 800, 9000, 5)) * env * boil
    x += 0.25 * noise(n, r, -3, 200, 2500) * env * drift(n, r, 38) ** 2
    x += 0.4 * grit(n, r, 1500 * env, 900, 7000, (0.2, 1.8), 2.2)
    for k in range(70):
        add(x, bubble(300 * 5 ** r.uniform(0, 1), r, 0.2, 0.03), r.uniform(0, s) ** 1.3, 0.3 * r.uniform(0.1, 1))
    add(x, burst(0.2, r, [(200, 900, -4, 0.003, 0.08), (900, 5000, -6, 0.004, 0.1)], 0.8), 0.0, 0.8)
    return apply(x, hp(150))


def wind_layer(n, r, calm=0.3):
    """Wind in old walls: a body that swells, and arrow slits that whistle when it is strong enough."""
    gust = drift(n, r, 0.45)
    gust = calm + (1 - calm) * gust ** 1.5
    fine = 0.8 + 0.2 * drift(n, r, 5)
    t = np.arange(n) / SR
    c1 = 240 * 2.2 ** gust
    c2 = 410 * 1.55 ** gust * (1 + 0.03 * drift(n, r, 1.3))
    c3 = 730 * 1.4 ** gust * (1 + 0.04 * drift(n, r, 1.7))
    src = noise(n, r, -3, 30, 7000)
    at = lambda s, c: np.interp(s, t, c)
    x = moving(src, lambda f, s: 0.9 * resonance(f, 90 * (1 + at(s, gust)), 0.8) + 0.8 * resonance(f, at(s, c1), 0.7) + 0.9 * at(s, gust) ** 2.5 * resonance(f, at(s, c2), 0.055) * 2.2 + 0.7 * at(s, gust) ** 3 * resonance(f, at(s, c3), 0.05) * 2.2 + 0.05 * resonance(f, 2600, 1.0), wrap=True)
    return x * gust * fine


@sound("wind", "engine", "wind in the arrow slits", 1, loop=True, level=-12.0, tags=("Wind", "Howl", "Wind noise (microphone)", "Whistling"))
def wind(r, i):
    return apply(wind_layer(samples(14.0), r, 0.3), hp(40), wrap=True)


@sound("wind_gust", "sky", "one gust round a tower", 3, tags=("Wind", "Howl", "Whoosh, swoosh, swish", "Wind noise (microphone)"))
def wind_gust(r, i):
    n = samples(5.5)
    return apply(wind_layer(n, r, 0.15) * swell(n, 2.2, 2.6, 1.5), hp(45))


@sound("thunder", "sky", "thunder a few miles off", 4, loud=-18.0, level=-8.0, tags=("Thunder", "Thunderstorm", "Rumble"))
def thunder(r, i):
    """A crooked channel, kilometres long: every bend arrives at its own time, and the air has eaten the top."""
    s = r.uniform(6.5, 9.0)
    n = samples(s)
    x = np.zeros(n)
    count = r.integers(30, 60)
    start = np.sort(np.concatenate([[0.05, 0.12], r.gamma(1.7, 1.15, count)]))
    for at in start:
        if at > s - 1.5:
            continue
        far = 1 + at / 2.5
        m = samples(1.8)
        peal = noise(m, r, -7, 90, 700 / far ** 0.8) * points(m, (0, 0), (0.008 * far ** 2, 1), (0.15, 0.55), (0.7, 0.2), (1.8, 0)) * (0.4 + 0.6 * drift(m, r, 25))
        add(x, peal, at, r.uniform(0.15, 1.0) ** 2 / far ** 0.7)
    add(x, burst(0.7, r, [(40, 200, 0, 0.006, 0.6), (200, 700, -5, 0.004, 0.45), (700, 2500 - 500 * i, -13, 0.003, 0.3)], 0.9, 70), 0.05, 0.6)
    h = room(r, (60, 40, 90), 2.2, 0.05, stereo=False)
    y = apply(conv(x, h)[:n], hp(36), lp(1100))
    return (unit(x) + 0.4 * unit(y)) * swell(n, 0.004, 2.5)


@sound("rain", "engine", "rain on the roof of the forecourt", 1, loop=True, level=-14.0, tags=("Rain", "Rain on surface", "Raindrop", "Water"))
def rain(r, i):
    n = samples(9.0)
    x = 0.5 * noise(n, r, -1, 400, 14000) * (0.85 + 0.15 * drift(n, r, 2))
    x += 1.0 * grit(n, r, 1400, 1500, 9000, (0.2, 1.2), 3.0, wrap=True)
    x += 1.2 * grit(n, r, 90, 500, 2600, (0.5, 3), 2.6, wrap=True)
    return apply(x, hp(200), wrap=True)


@sound("leaves", "touch", "leaves of the glasshouse move", 4, loud=-28.0, level=-10.0, tags=("Rustling leaves", "Rustle"))
def leaves(r, i):
    s = r.uniform(1.2, 2.2)
    n = samples(s)
    move = drift(n, r, 7) ** 1.8 * swell(n, s * 0.4, s * 0.5)
    x = grit(n, r, 2600 * move, 1600, 10000, (0.2, 1.4), 2.4) + 0.10 * noise(n, r, 0, 1200, 11000) * move
    return apply(x, hp(700), colour(r, 8, 1200, 9000, 5))


@sound("mist", "touch", "a nozzle sprays mist over the plants", 2, loud=-27.0, level=-12.0, tags=("Spray", "Hiss", "Steam"))
def mist(r, i):
    n = samples(2.6)
    env = points(n, (0, 0), (0.04, 0.8), (0.3, 1), (2.0, 0.95), (2.15, 0.2), (2.6, 0))
    x = apply(noise(n, r, 1, 1500, 17000), peak(5200, 7, 1.2)) * env * (0.8 + 0.2 * drift(n, r, 40))
    add(x, click(r, 0.05, 480, (1, 2.4, 4.4), 1, 0.8), 0.0, 0.3 * np.abs(x).max())
    for k in range(8):
        add(x, _drop(r, r.uniform(900, 1900)), 1.4 + r.uniform(0, 0.8), 0.05 * np.abs(x).max() * 4)
    return x
