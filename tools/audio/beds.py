"""One bed of air for each place: wide, slow, and without events that would give the loop away. The game adds those."""
from bells import D4, F4, _hall
from desk import _tube_light, relay
from doors import motor
from dsp import *
from elements import _fire, _stream, wind_layer
from machines import fan, hum, radio_static, whole
from registry import group, sound

group("Places")

LONG = 24.0


def wide(make):
    """Two takes of the same thing, one for each ear."""
    return np.stack([make(), make()])


def air(n, r, low, slope=-5, top=1800, breathe=0.3, rate=0.25):
    """The tone of an empty room."""
    level = 1 - breathe + breathe * drift(n, r, rate)
    return wide(lambda: noise(n, r, slope, low, top)) * level


def ring(x, r, notes, q=30, g=0.4):
    """Lets the walls answer at a few pitches."""
    y = apply(x, both(*[gain(1, bp(f * r.uniform(0.995, 1.005), q)) for f in notes]), wrap=True)
    return x + g * y / (y.std() + 1e-9) * x.std()


def far(x, r, size, t60, top=2500, wrap=True):
    """Moves something mono a few rooms away, into both ears."""
    h = room(r, size, t60, 0.2, 0.01)
    return np.stack([apply(conv(x, h[c], wrap=wrap)[:len(x)], lp(top), wrap=wrap) for c in (0, 1)])


def norm(x):
    return x / (x.std() + 1e-12)


@sound("amb_great_hall", "bed", "the great hall: high air, a fire's murmur, wind in the chimney", loop=True, tags=("Wind", "Wind noise (microphone)", "Inside, large room or hall", "Fire", "Rumble"))
def amb_great_hall(r, i):
    n = samples(LONG)
    x = 0.8 * norm(ring(air(n, r, 45, -6, 900), r, (73.4, 110, 146.8, 220), 24, 0.35))
    x += 0.40 * norm(wide(lambda: wind_layer(n, r, 0.25)))
    x += 0.30 * norm(far(_fire(n, r, 1.0, 0.6), r, (12, 6, 20), 1.4, 3500))
    return x


@sound("amb_alchemy_lab", "bed", "the lab: glass that boils, an extractor hood, tubes on the ceiling", loop=True, tags=("Boiling", "Gurgling", "Hum", "Mechanical fan", "Liquid"))
def amb_alchemy_lab(r, i):
    from elements import glass_bubbles
    n = samples(LONG)
    x = 0.55 * norm(wide(lambda: fan(n, r, 19, 7, 0.9, 0.7)))
    b = glass_bubbles(rng("amb lab bubbles"), 0)
    # Three columns at different places, from three moments of the same boil.
    k = len(b)
    turns = n // k
    long = np.tile(b, turns + 1)[:n]
    for at, w, g in ((0, -0.7, 0.5), (k // 3, 0.1, 0.35), (2 * k // 3, 0.75, 0.45)):
        x += g * pan(norm(np.roll(long, at)), w) * (0.7 + 0.3 * drift(n, r, 0.5))
    x += 0.16 * pan(norm(_tube_light(n, r, 0.3, wrap=True)), -0.3) + 0.10 * pan(norm(_tube_light(n, r, 0.3, wrap=True)), 0.5)
    x += 0.35 * norm(air(n, r, 60, -6, 700))
    return x


@sound("amb_reactor_crypt", "bed", "the crypt: pipes, pressure, something large that turns below", loop=True, tags=("Rumble", "Hum", "Throbbing", "Engine", "Vehicle"))
def amb_reactor_crypt(r, i):
    n = samples(LONG)
    x = 0.9 * norm(ring(air(n, r, 28, -7, 600, 0.4), r, (41.2, 55, 82.4, 110), 18, 0.6))
    t = np.arange(n) / SR
    for f, w in ((55, -0.3), (55.25, 0.3), (110.125, 0.0), (82.5, -0.5)):
        x += 0.22 * pan(np.sin(TAU * whole(f, n) * t + r.uniform(0, 6)) * (0.6 + 0.4 * drift(n, r, 0.4)), w)
    x += 0.30 * norm(wide(lambda: apply(noise(n, r, -2, 300, 5000), peak(900, 10, 3), peak(1700, 8, 4), wrap=True) * (0.5 + 0.5 * drift(n, r, 0.8))))
    x += 0.35 * norm(far(motor(n, r, 0.9 + 0.1 * drift(n, r, 0.3), 25, 9, wrap=True), r, (10, 5, 20), 2.0, 900))
    return x


@sound("amb_archive", "bed", "the archive: paper swallows everything but the lamps", loop=True, loud=-31.0, tags=("Inside, small room", "Hum", "Mains hum", "Silence", "Wind noise (microphone)"))
def amb_archive(r, i):
    n = samples(LONG)
    x = 0.9 * norm(air(n, r, 50, -7, 700, 0.35))
    x += 0.14 * norm(pan(hum(n, r, ((2, 1.0), (4, 0.5), (6, 0.25))), -0.2)) + 0.10 * norm(pan(hum(n, r, ((2, 1.0), (4, 0.6), (8, 0.2)), 60.02), 0.5))
    x += 0.10 * norm(wide(lambda: noise(n, r, -2, 500, 6000)))
    x += 0.16 * norm(wide(lambda: wind_layer(n, r, 0.1)))
    return x


@sound("amb_signals_room", "bed", "the signals room: a dozen receivers, all of them between stations", loop=True, tags=("Static", "Radio", "Hum", "White noise", "Mains hum"))
def amb_signals_room(r, i):
    n = samples(LONG)
    x = 0.55 * norm(air(n, r, 50, -6, 900)) + 0.22 * norm(pan(hum(n, r, ((1, 0.6), (2, 1.0), (3, 0.4), (4, 0.5), (6, 0.3), (10, 0.12))), 0))
    a = np.tile(radio_static(rng("amb radio"), 0), 3)[:n]
    a = np.pad(a, (0, n - len(a)))
    x += 0.26 * pan(norm(a), -0.6) + 0.20 * pan(norm(apply(np.roll(a, n // 2 + 7777), bp(1100, 1.2), wrap=True)), 0.7)
    t = np.arange(n) / SR
    for f, w, g in ((612, 0.4, 0.05), (1431, -0.8, 0.03), (877, 0.9, 0.035)):  # carriers that nobody listens to
        x += g * pan(np.sin(TAU * whole(f, n) * t + 2.5 * np.sin(TAU * whole(0.21, n) * t + f)) * drift(n, r, 0.5) ** 2, w)
    row = np.zeros(n)
    at = 0.3
    while at < LONG - 0.4:
        for _ in range(r.integers(1, 7)):
            add(row, relay(r, r.uniform(0.3, 1)), at, 1, True)
            at += 0.055
        at += r.exponential(0.5)
    x += 0.8 * pan(row, 0.2)
    return x


@sound("amb_foundry", "bed", "the foundry: a furnace draws breath, belts run, steel is struck far off", loop=True, tags=("Rumble", "Engine", "Vehicle", "Mechanisms", "Fire", "Wind"))
def amb_foundry(r, i):
    n = samples(LONG)
    x = 0.8 * norm(ring(air(n, r, 32, -6, 1100, 0.5, 0.4), r, (65, 98, 131), 14, 0.4))
    x += 0.55 * norm(wide(lambda: _fire(n, r, 1.7, 0.4)))
    belt = motor(n, r, np.ones(n), 22, 15, wrap=True) * (0.8 + 0.2 * np.sin(TAU * whole(1.5, n) * np.arange(n) / SR))
    x += 0.35 * norm(far(belt, r, (16, 7, 26), 1.6, 1500))
    from elements import forge_hammer
    row = np.zeros(n)
    for k in range(18):
        if k % 9 < 6:
            add(row, forge_hammer(rng("amb hammer/%d" % (k % 4)), k % 6), 1.0 + 1.28 * k + r.normal(0, 0.03), r.uniform(0.6, 1), True)
    x += 0.32 * norm(far(row, r, (30, 9, 50), 2.6, 1800))
    return x


@sound("amb_observatory", "bed", "the observatory: thin wind on the dome, and the sky, which hums a little", loop=True, loud=-29.0, tags=("Wind", "Wind noise (microphone)", "Ambient music", "Singing bowl", "Hum"))
def amb_observatory(r, i):
    n = samples(LONG)
    t = np.arange(n) / SR
    x = 0.75 * norm(wide(lambda: wind_layer(n, r, 0.2))) + 0.45 * norm(air(n, r, 60, -5, 1500))
    for f, g in ((D4 * 2, 0.10), (440 * 2, 0.07), (D4 * 3.0, 0.05), (F4 * 4, 0.035), (2349, 0.02)):
        level = np.clip(drift(n, r, 0.35) * 1.6 - 0.5, 0, 1) ** 1.5
        for s, w in ((-1, -0.7), (1, 0.7)):
            x += g * pan(np.sin(TAU * whole(f * (1 + s * 0.0006), n) * t + r.uniform(0, 6)) * level, w)
    return x


@sound("amb_glasshouse", "bed", "the glasshouse: fans, wet leaves, insects under the lamps", loop=True, tags=("Cricket", "Insect", "Mechanical fan", "Outside, rural or natural", "Hum"))
def amb_glasshouse(r, i):
    from creatures import crickets
    n = samples(LONG)
    x = 0.6 * norm(wide(lambda: fan(n, r, 14, 5, 1.1, 0.5))) + 0.10 * norm(pan(_tube_light(n, r, 0.2, wrap=True), 0.3))
    k = crickets(rng("amb crickets"), 0)
    c = np.pad(np.tile(k, 2), (0, n))[:n]
    m = samples(1.0)
    c[2 * len(k) - m:2 * len(k)] *= np.linspace(1, 0, m)
    c[:m] *= np.linspace(0, 1, m)
    x += 0.20 * pan(norm(c), -0.55) + 0.12 * pan(norm(np.roll(c, n // 3)), 0.75)
    x += 0.24 * norm(wide(lambda: _stream(n, r, 60, 0.8, 0.2)))
    x += 0.10 * norm(wide(lambda: grit(n, r, 500 * drift(n, r, 0.7) ** 3, 1800, 9000, (0.2, 1.2), 2.6, wrap=True)))
    return x


@sound("amb_office", "bed", "the manager's office: a small warm room, a clock, a wireless next door", loop=True, loud=-31.0, tags=("Inside, small room", "Clock", "Tick-tock", "Tick", "Hum"))
def amb_office(r, i):
    from bells import clock_tick
    n = samples(LONG)
    x = 0.9 * norm(air(n, r, 55, -7, 800, 0.3)) + 0.12 * norm(pan(hum(n, r, ((2, 1.0), (4, 0.4), (6, 0.2))), 0.4))
    tick = clock_tick(rng("amb clock"), 0)
    x += 0.24 * pan(norm(np.tile(tick, 6)), -0.55)
    t = np.arange(n) / SR
    tune = sum(np.sin(TAU * whole(f, n) * t + r.uniform(0, 6)) * np.clip(drift(n, r, 1.1) * 1.6 - 0.6, 0, 1) for f in (293.7, 349.2, 440.0, 523.3, 587.3))
    x += 0.16 * norm(far(np.tanh(tune), r, (4, 3, 6), 0.5, 1200))
    x += 0.14 * norm(wide(lambda: wind_layer(n, r, 0.1)))
    return x


@sound("amb_gallery", "bed", "the gallery round the shaft: the whole keep, far away", loop=True, tags=("Inside, large room or hall", "Rumble", "Hum", "Wind", "Echo"))
def amb_gallery(r, i):
    n = samples(LONG + 6)
    x = 0.9 * norm(ring(air(n, r, 34, -6, 900, 0.4), r, (36.7, 55, 73.4, 110, 146.8), 26, 0.5))
    x += 0.30 * norm(wide(lambda: wind_layer(n, r, 0.15)))
    machine = motor(n, r, 0.95 + 0.05 * drift(n, r, 0.3), 29, 11, wrap=True)
    x += 0.22 * norm(far(machine, r, (28, 28, 28), 3.6, 700))
    x += 0.07 * norm(pan(hum(n, r, ((2, 1.0), (4, 0.5), (6, 0.2))), 0))
    return x


@sound("amb_forecourt", "bed", "outside, at night: wind over grass, crickets, the moat", loop=True, tags=("Wind", "Cricket", "Outside, rural or natural", "Insect", "Stream"))
def amb_forecourt(r, i):
    from creatures import crickets
    n = samples(LONG + 4)
    x = 0.8 * norm(wide(lambda: wind_layer(n, r, 0.3)))
    x += 0.30 * norm(wide(lambda: noise(n, r, -1, 900, 9000) * drift(n, r, 0.6) ** 1.5))
    k = crickets(rng("amb crickets outside"), 0)
    c = np.pad(np.tile(k, 2), (0, n))[:n]
    m = samples(1.5)
    c[2 * len(k) - m:2 * len(k)] *= np.linspace(1, 0, m)
    c[:m] *= np.linspace(0, 1, m)
    x += 0.10 * norm(far(c, r, (40, 20, 60), 0.6, 9000)) + 0.05 * pan(norm(np.roll(c, n // 2)), 0.8)
    x += 0.16 * norm(wide(lambda: _stream(n, r, 160, 1.6, 0.4)))
    return x


@sound("build_loop", "bed", "the loading screen: the castle is being put together", loop=True, loud=-24.0, level=-4.0, tags=("Rumble", "Mechanisms", "Hammer", "Engine"))
def build_loop(r, i):
    from desk import teletype
    from doors import clunk, grind
    n = samples(16.0)
    # grind is not periodic by itself: join it with a cross-fade.
    m = samples(1.5)
    g = 0.7 * norm(wide(lambda: grind(n + m, r, 0.25 + 0.75 * drift(n + m, r, 0.5) ** 1.5, 0.8, 0.4)))
    u = np.linspace(0, np.pi / 2, m)
    x = g[:, :n].copy()
    x[:, :m] = g[:, :m] * np.sin(u) + g[:, n:] * np.cos(u)
    x += 0.5 * norm(ring(air(n, r, 30, -6, 800), r, (36.7, 73.4, 110), 20, 0.5))
    hits = np.zeros((2, n))
    for k in range(16):  # masons, riveters, somebody with a crowbar
        w = r.uniform(-0.8, 0.8)
        add(hits, pan(clunk(r, 0.9, r.uniform(0.6, 1.6), 1.0, r.uniform(0.8, 1.5), r.uniform(60, 180)), w), 1.0 * k + r.choice([0, 0.25, 0.5]) + r.normal(0, 0.02), r.uniform(0.3, 1), True)
    h = room(r, (28, 28, 28), 2.6, 0.3, 0.02)
    x += 0.55 * norm(np.stack([conv(hits[c], h[c], wrap=True) for c in (0, 1)]) * 0.6 + hits * 0.4)
    tele = teletype(rng("teletype/0"), 0)
    line = np.zeros(n)
    add(line, tele, 1.0, 1, True)
    x += 0.10 * pan(norm(line), 0.55)
    return x
