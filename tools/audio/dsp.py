"""Building blocks for the sounds of Quarter-Life: noise, filters, modes, grains, rooms, loudness.

Everything works on float64 arrays at SR. A stereo signal has the shape (2, n). Functions with `wrap` treat the
signal as one turn of a loop: what runs over the end comes back at the start, so such a loop has no seam at all.
"""
import numpy as np

SR = 44100
TAU = 2 * np.pi


def samples(seconds):
    return int(round(seconds * SR))


def silence(seconds):
    return np.zeros(samples(seconds))


def db(x):
    return 10.0 ** (np.asarray(x, float) / 20.0)


def rng(name, seed=25):
    """A generator that depends on the name alone, so a new sound never changes an old one."""
    h = 2166136261
    for b in name.encode():
        h = ((h ^ b) * 16777619) & 0xFFFFFFFF
    return np.random.default_rng([seed, h])


# --- filters ----------------------------------------------------------------------------------------------------------
# A filter is a function from z^-1 on the unit circle to a complex gain. Applied in the frequency domain it is the exact
# recursive filter, without a slow loop.

def _fast(n):
    """The next length that the FFT likes."""
    best = 1 << int(np.ceil(np.log2(n)))
    for a in (9, 15, 5, 3, 25, 27):
        k = a << max(0, int(np.ceil(np.log2(n / a))))
        if n <= k < best:
            best = k
    return best


def apply(x, *filters, wrap=False, tail=0.5):
    """Runs x through filters. The result has the length of x. `tail` is how long a filter may ring, in seconds."""
    n = x.shape[-1]
    m = n if wrap else _fast(n + samples(tail))
    spec = np.fft.rfft(x, m)
    zi = np.exp(-1j * TAU * np.arange(spec.shape[-1]) / m)
    for f in filters:
        spec = spec * f(zi)
    return np.fft.irfft(spec, m)[..., :n]


def _biquad(b0, b1, b2, a0, a1, a2):
    return lambda zi: (b0 + zi * (b1 + zi * b2)) / (a0 + zi * (a1 + zi * a2))


def _w(f, q):
    w = TAU * min(f, SR * 0.49) / SR
    return np.cos(w), np.sin(w) / (2 * q), w


def _cascade(make, order):
    """Butterworth of an even order, or a single second-order section."""
    qs = [1 / (2 * np.cos(np.pi * (2 * k + 1) / (2 * order))) for k in range(order // 2)]
    sections = [make(q) for q in qs]

    def run(zi):
        y = 1.0
        for s in sections:
            y = y * s(zi)
        return y
    return run


def lp(f, order=2):
    def make(q):
        c, a, _ = _w(f, q)
        return _biquad((1 - c) / 2, 1 - c, (1 - c) / 2, 1 + a, -2 * c, 1 - a)
    return _cascade(make, order)


def hp(f, order=2):
    def make(q):
        c, a, _ = _w(f, q)
        return _biquad((1 + c) / 2, -(1 + c), (1 + c) / 2, 1 + a, -2 * c, 1 - a)
    return _cascade(make, order)


def bp(f, q=1.0):
    c, a, _ = _w(f, q)
    return _biquad(a, 0, -a, 1 + a, -2 * c, 1 - a)


def peak(f, gain, q=1.0):
    c, a, _ = _w(f, q)
    g = 10 ** (gain / 40)
    return _biquad(1 + a * g, -2 * c, 1 - a * g, 1 + a / g, -2 * c, 1 - a / g)


def shelf(f, gain, high=True):
    g = 10 ** (gain / 40)
    c, a, _ = _w(f, 0.707)
    k = 2 * np.sqrt(g) * a
    s = 1 if high else -1
    return _biquad(g * ((g + 1) + s * (g - 1) * c + k), -s * 2 * g * ((g - 1) + s * (g + 1) * c), g * ((g + 1) + s * (g - 1) * c - k),
                   (g + 1) - s * (g - 1) * c + k, s * 2 * ((g - 1) - s * (g + 1) * c), (g + 1) - s * (g - 1) * c - k)


def both(*filters):
    """Filters side by side: the sum of their outputs."""
    return lambda zi: sum(f(zi) for f in filters)


def gain(g, f):
    return lambda zi: g * f(zi)


def moving(x, shape, wrap=False, block=1024):
    """A filter that changes with time. shape(f, t) gives the magnitude for frequencies f at the times t (a column)."""
    n = x.shape[-1]
    hop = block // 4
    if wrap:
        # A whole number of frames in the loop, so that the windows close on themselves.
        count = max(4, int(round(n / hop)))
        starts = np.round(np.arange(count) * n / count).astype(int)
    else:
        starts = np.arange(-block + hop, n, hop)
    win = np.sin(np.pi * (np.arange(block) + 0.5) / block)
    f = np.fft.rfftfreq(block, 1 / SR)
    out = np.zeros(n)
    weight = np.zeros(n)
    for part in np.array_split(starts, max(1, len(starts) // 512)):
        idx = part[:, None] + np.arange(block)
        inside = np.ones(idx.shape) if wrap else (idx >= 0) & (idx < n)
        idx = idx % n if wrap else np.clip(idx, 0, n - 1)
        seg = np.fft.rfft(x[idx] * inside * win)
        seg = np.fft.irfft(seg * shape(f, ((part + block / 2) / SR)[:, None]), block) * win
        np.add.at(out, idx, seg * inside)
        np.add.at(weight, idx, np.broadcast_to(win ** 2, idx.shape) * inside)
    return out / np.maximum(weight, 1e-3)


def resonance(f, centre, width):
    """A soft bump in dB terms for `moving`: centre may change with time; width is in octaves."""
    return np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / centre) / width) ** 2)


# --- sources ----------------------------------------------------------------------------------------------------------

def noise(n, r, slope=0.0, low=20.0, high=20000.0):
    """Noise with a unit RMS whose spectrum falls by `slope` dB per octave, and faster outside of low to high.
    One period of it repeats without a seam."""
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = f[1]
    mag = (f / 1000.0) ** (slope / 6.0206) / np.sqrt(1 + (low / f) ** 6) / np.sqrt(1 + (f / high) ** 5)
    mag[0] = 0
    x = np.fft.irfft(mag * np.exp(1j * r.uniform(0, TAU, len(f))) * r.rayleigh(1.0, len(f)), n)
    return x / (np.sqrt(np.mean(x ** 2)) + 1e-12)


def drift(n, r, rate, low=0.0, high=1.0):
    """A slow random curve between low and high that closes on itself. rate: changes per second."""
    m = max(4, int(round(n / SR * rate)))
    points = r.uniform(0, 1, m)
    points = (points - points.min()) / (np.ptp(points) + 1e-9)
    t = np.arange(n) * m / n
    i = t.astype(int)
    u = t - i
    u = u * u * (3 - 2 * u)
    return low + (high - low) * (points[i % m] * (1 - u) + points[(i + 1) % m] * u)


def tone(freq, n, phase=0.0):
    """A sine whose frequency is a number or a curve."""
    if np.ndim(freq) == 0:
        return np.sin(TAU * freq * np.arange(n) / SR + phase)
    return np.sin(TAU * np.cumsum(freq) / SR + phase)


def saw(freq, n, r=None, top=9000.0, tilt=1.0):
    """A band-limited saw. tilt 1 is a true saw, more is duller."""
    f = np.broadcast_to(np.asarray(freq, float), (n,))
    ph = TAU * np.cumsum(f) / SR + (0.0 if r is None else r.uniform(0, TAU))
    x = np.zeros(n)
    for k in range(1, int(top / f.min()) + 1):
        x += np.sin(k * ph) * np.where(k * f < top, 1.0, 0.0) / k ** tilt
    return x


# --- envelopes --------------------------------------------------------------------------------------------------------

def decay(n, t60):
    return 10.0 ** (-3.0 * np.arange(n) / (max(t60, 1e-4) * SR))


def points(n, *pairs, curve=1.0):
    """Straight lines through (seconds, value) pairs."""
    t = np.arange(n) / SR
    v = np.interp(t, [p[0] for p in pairs], [p[1] for p in pairs])
    return v ** curve if curve != 1.0 else v


def swell(n, rise, fall, power=2.0):
    """Up in `rise` seconds, down over the last `fall` seconds, both rounded."""
    e = np.ones(n)
    a, b = min(n, samples(rise)), min(n, samples(fall))
    if a > 1:
        e[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** power
    if b > 1:
        e[-b:] *= np.sin(np.linspace(np.pi / 2, 0, b)) ** power
    return e


def fades(x, a=0.001, b=0.01):
    return x * swell(x.shape[-1], a, b)


# --- things that are struck ----------------------------------------------------------------------------------------------

def modal(n, modes):
    """Damped sines. modes: rows of (frequency, t60, amplitude[, phase])."""
    out = np.zeros(n)
    t = np.arange(n) / SR
    for m in modes:
        f, t60, a = m[0], m[1], m[2]
        if f >= SR * 0.46 or a == 0:
            continue
        k = min(n, samples(t60 * 1.35))
        out[:k] += a * np.exp(-6.9078 * t[:k] / t60) * np.sin(TAU * f * t[:k] + (m[3] if len(m) > 3 else 0.0))
    return out


def contact(ms, r=None, rough=0.0):
    """The push of a blow: soft and long, or short and hard. rough adds the small slips of dirty surfaces."""
    n = max(3, samples(ms / 1000))
    p = np.sin(np.pi * np.arange(n) / (n - 1)) ** 2
    if r is not None and rough > 0:
        p = p * (1 + rough * r.normal(0, 1, n))
    return p / np.abs(p).sum()


def hit(n, modes, ms=0.5, r=None, rough=0.0):
    """Modes struck by a blow of a given hardness."""
    return conv(modal(n, modes), contact(ms, r, rough))[:n]


def plate(r, low, count, t60, size=(1.0, 0.62), damping=0.35, spot=None, spread=0.03):
    """Modes of a plate with a lowest frequency `low`, struck at a random spot: every strike differs as it does in life."""
    x, y = spot if spot is not None else (r.uniform(0.15, 0.85), r.uniform(0.15, 0.85))
    rows = []
    a, b = size
    base = 1 / a ** 2 + 1 / b ** 2
    for m in range(1, 9):
        for k in range(1, 9):
            f = low * (m ** 2 / a ** 2 + k ** 2 / b ** 2) / base
            amp = abs(np.sin(m * np.pi * x) * np.sin(k * np.pi * y))
            rows.append((f, amp))
    rows.sort()
    out = []
    for f, amp in rows[:count]:
        f *= 1 + r.normal(0, spread)
        out.append((f, t60 * (low / f) ** damping, amp * (low / f) ** 0.25, r.uniform(0, 0.6)))
    return out


BAR = (1.0, 2.756, 5.404, 8.933, 13.344, 18.638)
BELL = ((0.5, 1.6, 0.55), (1.0, 1.0, 1.0), (1.19, 0.85, 0.75), (1.5, 0.55, 0.35), (2.0, 0.7, 1.15), (2.51, 0.45, 0.5), (2.66, 0.42, 0.5), (3.01, 0.42, 0.95), (4.17, 0.32, 0.9), (5.43, 0.24, 0.75), (6.8, 0.18, 0.6), (8.2, 0.13, 0.45), (9.7, 0.09, 0.35), (11.3, 0.06, 0.25))


def bar(r, low, t60, bright=1.0, damping=0.7, spread=0.004):
    return [(low * k * (1 + r.normal(0, spread)), t60 / k ** damping, bright ** i * r.uniform(0.6, 1.0)) for i, k in enumerate(BAR)]


def bell(r, f, t60, bright=1.0, beat=0.6):
    """A cast bell with pairs of modes that beat slowly."""
    out = []
    for i, (k, d, a) in enumerate(BELL):
        split = beat * r.uniform(0.4, 1.0)
        for s, w in ((-0.5, 1.0), (0.5, r.uniform(0.3, 0.8))):
            out.append((f * k + s * split, t60 * d, a * w * bright ** i, r.uniform(0, 0.4)))
    return out


def burst(seconds, r, rows, rough=0.6, grain=260):
    """The part of a blow that has no pitch: noise in bands that each come and go at their own pace.
    rows: (low Hz, high Hz, level dB, rise s, t60 s[, delay s]). rough: how uneven it is, grain: how fast that changes."""
    n = samples(seconds)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for row in rows:
        low, high, level, rise, t60 = row[:5]
        at = t - (row[5] if len(row) > 5 else 0.0)
        env = np.where(at < 0, 0, np.clip(at / max(rise, 2e-4), 0, 1) * 10.0 ** (-3 * np.maximum(at - rise, 0) / t60))
        x = apply(r.normal(0, 1, n), hp(low, 4), lp(high, 4))
        x /= np.sqrt(np.mean(x ** 2)) + 1e-12
        uneven = (1 - rough) + rough * 2.2 * drift(n, r, grain) ** 1.6
        out += x * env * uneven * 10 ** (level / 20)
    return out


def colour(r, count=16, low=160, high=9000, depth=7.0, q=4.0):
    """The dents and bumps that any real object leaves in a spectrum."""
    rows = [peak(low * (high / low) ** r.uniform(0, 1), r.uniform(-depth, depth), q * r.uniform(0.6, 1.6)) for _ in range(count)]

    def run(zi):
        y = 1.0
        for f in rows:
            y = y * f(zi)
        return y
    return run


# --- many small things -----------------------------------------------------------------------------------------------------

def add(buf, x, at, g=1.0, wrap=False):
    """Mixes x into buf at the time `at` (seconds)."""
    i, n = samples(at), buf.shape[-1]
    if wrap:
        i %= n
        while x.shape[-1] > 0:
            k = min(x.shape[-1], n - i)
            buf[..., i:i + k] += g * x[..., :k]
            x, i = x[..., k:], 0
        return buf
    if i < 0:
        x, i = x[..., -i:], 0
    k = min(x.shape[-1], n - i)
    if k > 0:
        buf[..., i:i + k] += g * x[..., :k]
    return buf


def grit(n, r, density, low, high, ms=(0.3, 2.5), power=2.2, wrap=False):
    """Crumbs under a boot: tiny taps at random times. density: a rate per second, or a curve of it.
    Loudness follows a power law, so that a few are loud and most are not."""
    d = np.broadcast_to(np.asarray(density, float), (n,))
    total = d.sum() / SR
    count = r.poisson(total)
    out = np.zeros(n + samples(0.03))
    if count == 0:
        return out[:n]
    at = np.searchsorted(np.cumsum(d) / d.sum(), r.uniform(0, 1, count))
    amp = r.uniform(0.02, 1, count) ** power
    f = low * (high / low) ** r.uniform(0, 1, count)
    t60 = r.uniform(ms[0], ms[1], count) / 1000 * 3
    ph = r.uniform(0, TAU, count)
    k = samples(0.03)
    t = np.arange(k) / SR
    for i in range(count):
        m = min(k, samples(t60[i] * 1.2) + 2)
        out[at[i]:at[i] + m] += amp[i] * np.exp(-6.9 * t[:m] / t60[i]) * np.sin(TAU * f[i] * t[:m] + ph[i])
    if wrap:
        out[:k] += out[n:]
    return out[:n]


def bubble(f, r, rise=0.12, t60=None):
    """One bubble (Minnaert): a sine that dies quickly and climbs as the bubble nears the surface."""
    d = t60 if t60 else 6.9 / (0.13 * f + 0.0072 * f ** 1.5 / 10)
    n = samples(min(d * 1.3, 0.6))
    t = np.arange(n) / SR
    x = np.sin(TAU * (f * t + 0.5 * f * rise / d * t ** 2)) * np.exp(-6.9 * t / d)
    a = min(n, samples(0.0012))
    x[:a] *= np.linspace(0, 1, a)
    return x


# --- rooms ----------------------------------------------------------------------------------------------------------------

def conv(x, h, wrap=False):
    n, m = x.shape[-1], h.shape[-1]
    if wrap:
        k = n * int(np.ceil(m / n))
        folded = np.pad(h, [(0, 0)] * (h.ndim - 1) + [(0, k - m)]).reshape(h.shape[:-1] + (-1, n)).sum(-2)
        return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(folded), n)
    k = _fast(n + m - 1)
    return np.fft.irfft(np.fft.rfft(x, k) * np.fft.rfft(h, k), k)[..., :n + m - 1]


def room(r, size, t60, bright=0.5, pre=0.0, direct=0.0, width=1.0, stereo=True):
    """The answer of a made-up room. size: metres of its three sides. t60: seconds at 500 Hz. bright: how long the top
    lasts against the middle (0 to 1). Early echoes come from the walls (image sources), the rest is noise that dies."""
    n = samples(t60 * 1.25 + 0.05)
    chans = 2 if stereo else 1
    out = np.zeros((chans, n))
    lx, ly, lz = size
    src = np.array([lx * r.uniform(0.3, 0.45), ly * 0.35, lz * r.uniform(0.55, 0.7)])
    ear = np.array([lx * 0.52, ly * 0.33, lz * 0.35])
    first = np.linalg.norm(src - ear) / 343
    for i in range(-2, 3):
        for j in range(-2, 3):
            for k in range(-2, 3):
                order = abs(i) + abs(j) + abs(k)
                if order == 0 or order > 3:
                    continue
                img = np.array([(i * lx + (src[0] if i % 2 == 0 else lx - src[0])), (j * ly + (src[1] if j % 2 == 0 else ly - src[1])), (k * lz + (src[2] if k % 2 == 0 else lz - src[2]))])
                v = img - ear
                dist = np.linalg.norm(v)
                at = samples(dist / 343 - first + pre)
                if at >= n - 40:
                    continue
                g = 0.72 ** order * (first * 343) / dist
                pan = np.clip(v[0] / dist, -1, 1) * width
                # A wall is not a mirror: the echo is a few samples wide.
                blur = r.normal(0, 1, 24) * np.exp(-np.arange(24) / 5.0)
                blur[0] += 2.0
                for c in range(chans):
                    side = 1.0 if chans == 1 else np.sqrt(0.5 * (1 + (pan if c else -pan)))
                    out[c, at:at + 24] += g * side * blur / 2.4
    t = np.arange(n) / SR
    edges = [60, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    rel = np.interp(np.log2(np.array(edges)), [6, 9, 14], [1.15, 1.0, 0.12 + 0.55 * bright])
    start = pre + first * 0.8
    for f, k in zip(edges, rel):
        env = np.exp(-6.9 * np.maximum(t - start, 0) / (t60 * k)) * np.clip((t - start) / 0.02, 0, 1)
        for c in range(chans):
            out[c] += 0.05 * apply(r.normal(0, 1, n), bp(f, 1.1)) * env * np.interp(f, [60, 500, 16000], [0.5, 1.0, 0.7])
    if direct > 0:
        out[:, 0] += direct
    return out if stereo else out[0]


def aired(x, r, size=(7, 4, 9), t60=0.35, wet=0.5):
    """A little of the place where a big thing is bolted to the wall. The rooms of the game add the rest."""
    h = room(r, size, t60, 0.4, stereo=False)
    y = conv(x, h)
    y *= wet * np.sqrt((x ** 2).sum() / ((y ** 2).sum() + 1e-12))
    y[:len(x)] += x
    return y


# --- colour ---------------------------------------------------------------------------------------------------------------

def drive(x, amount):
    """Soft clipping, level about kept. Fine for one stage; heavy use needs a low-pass after it."""
    return np.tanh(x * amount) / np.tanh(amount)


def unit(x):
    return x / (np.abs(x).max() + 1e-12)


def pan(x, where):
    """Mono to stereo with constant power. where: -1 to 1, a number or a curve."""
    a = (np.asarray(where, float) + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)])


def spin(x, r):
    """Two turned copies: makes one steady mono sound wide. Give it its envelope afterwards, or its end lands in the middle."""
    n = x.shape[-1]
    return np.stack([x, np.roll(x, int(r.integers(n // 5, n // 2)))])


# --- loudness -------------------------------------------------------------------------------------------------------------

def _k_weight(zi):
    """ITU-R BS.1770: the head, then what the ear does not hear in the bass."""
    f = np.abs(np.angle(zi)) * SR / TAU
    head = shelf(1681.97, 4.0)(zi)
    s = 1j * np.maximum(f, 0.01) / 38.135
    return head * (s * s / (s * s + s / 0.5003 + 1))


def loudness(x, window=0.4):
    """Loudness in LUFS of the loudest `window` seconds, and gated over the whole."""
    y = np.atleast_2d(apply(x, _k_weight, tail=0.2))
    p = (y ** 2).sum(0)
    w = min(len(p), samples(window))
    c = np.concatenate([[0], np.cumsum(p)])
    hop = max(1, w // 4)
    at = np.arange(0, len(p) - w + 1, hop)
    m = (c[at + w] - c[at]) / samples(window)
    lufs = lambda v: -0.691 + 10 * np.log10(v + 1e-12)
    keep = m[lufs(m) > -70]
    whole = -70.0
    if len(keep):
        keep = keep[lufs(keep) > lufs(keep.mean()) - 10]
        whole = lufs(keep.mean())
    return float(lufs(m.max())), float(whole)


def true_peak(x):
    """Peak between the samples, at four times the rate."""
    x = np.atleast_2d(x)
    n = x.shape[-1]
    top = 0.0
    step = 1 << 16
    for i in range(0, n, step):
        part = x[:, max(0, i - 64):i + step + 64]
        m = part.shape[-1]
        k = np.fft.rfft(part)
        up = np.fft.irfft(np.pad(k, ((0, 0), (0, m * 2 + 1 - k.shape[-1]))), m * 4) * 4
        top = max(top, float(np.abs(up).max()))
    return top


def limit(x, ceiling, look=0.003):
    """Turns single peaks down just before they come and leaves the rest alone."""
    need = np.minimum(1.0, ceiling / np.maximum(np.abs(np.atleast_2d(x)).max(0), 1e-9))
    if need.min() >= 1.0:
        return x
    w = 2 * samples(look) + 1
    view = np.lib.stride_tricks.sliding_window_view
    low = view(np.pad(need, w // 2, mode="edge"), w).min(-1)
    c = np.cumsum(np.concatenate([[0], np.pad(low, w // 2, mode="edge")]))
    return x * ((c[w:] - c[:-w]) / w)
