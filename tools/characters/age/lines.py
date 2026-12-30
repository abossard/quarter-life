#!/usr/bin/env python3
"""Draws what the years do to a face, in the UV space that the heads of all Rocketbox avatars share.

    python3 -I lines.py --out GAME/characters/age

Everything is drawn from curves and noise (own work, nothing scanned):
  lines.webp        RG slope of the skin, B shade in the furrow. Two squares, each covers RECT of the head texture:
                    above the fine lines: crow's feet, under the eyes, first lines of the forehead
                    below those of later years: folds beside nose and mouth, furrows, bags, neck
                    One picture, because a browser gives a material only few of them (docs/DESIGN.md, Pictures).
  shape.webp        whole head texture. R where hair greys first, G how far skin sinks, B how far it swells (0.5 = not)
  grain.webp        tiles. R spots, darker ones come first, G strands, B mottling, A creases of thin skin
Heights are in millimetres, so that the slopes are those of real furrows. Needs pillow and numpy.
"""
import argparse, os
import numpy as np
from PIL import Image

RECT = (0.15, 0.08, 0.70)      # u, v and size of the square; the shader has the same numbers
N = 1536
MM = 610.0                     # millimetres of skin per unit of UV, measured on the front of the face
PX = N / RECT[2]               # pixels per unit of UV
STEP = MM / PX                 # millimetres per pixel
SLOPE = 0.9                    # slope that a channel holds at its ends

rng = np.random.default_rng(1925)

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://characters/age/{name}"

[params]

compress/mode={mode}
compress/high_quality=true
compress/lossy_quality=0.7
compress/normal_map=2
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=false
detect_3d/compress_to=0
"""

def blur(x, sigma):
    """Gauss, by three box passes with repeated edges."""
    r = max(int(round(sigma * 0.94)), 0)
    if r == 0:
        return x
    for _ in range(3):
        for axis in (0, 1):
            pad = [(r + 1, r) if i == axis else (0, 0) for i in range(2)]
            c = np.cumsum(np.pad(x, pad, mode="edge").astype(np.float64), axis)
            n = x.shape[axis]
            x = (np.take(c, range(2 * r + 1, 2 * r + 1 + n), axis) - np.take(c, range(0, n), axis)) / (2 * r + 1)
    return x

def noise(n, cells, octaves=3, stretch=(1, 1), tile=False):
    """Smooth noise between about -1 and 1."""
    out, amp, total = np.zeros((n, n)), 1.0, 0.0
    for o in range(octaves):
        cy, cx = max(int(cells / stretch[1] * 2 ** o), 1), max(int(cells / stretch[0] * 2 ** o), 1)
        g = rng.normal(size=(cy + (0 if tile else 3), cx + (0 if tile else 3)))
        y, x = (np.arange(n) + 0.5) / n * cy, (np.arange(n) + 0.5) / n * cx
        iy, ix = np.floor(y).astype(int), np.floor(x).astype(int)
        fy, fx = y - iy, x - ix
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        at = lambda a, b: g[np.ix_((iy + a) % g.shape[0], (ix + b) % g.shape[1])]
        out += amp * ((at(0, 0) * (1 - fx) + at(0, 1) * fx) * (1 - fy)[:, None] + (at(1, 0) * (1 - fx) + at(1, 1) * fx) * fy[:, None])
        total += amp
        amp *= 0.55
    return out / total

# ---------------------------------------------------------------- curves on the skin

U = RECT[0] + (np.arange(N) + 0.5) / PX
V = RECT[1] + (np.arange(N) + 0.5) / PX

def smooth(points, count=48):
    """Catmull-Rom through the points."""
    p = np.asarray(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(p) - 2):
        t = np.linspace(0, 1, count, endpoint=False)[:, None]
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.vstack(out + [p[-2:-1]])

def wander(line, amount):
    """Skin never folds along a perfect curve. Short lines stray less."""
    k = np.linspace(0, 1, len(line))
    d = np.gradient(line, axis=0)
    size = np.linalg.norm(d, axis=1).sum() * MM
    side = np.stack([-d[:, 1], d[:, 0]], 1) / (np.linalg.norm(d, axis=1, keepdims=True) + 1e-9)
    w = sum(rng.normal() / f ** 1.5 * np.sin(k * np.pi * f + rng.uniform(0, 6.3)) for f in (0.8, 1.7, 3.1, 5.3))
    return line + side * (w * amount * min(size / 35.0, 1.2) / MM)[:, None]

def furrow(h, points, depth, width, lip=0.30, swell=0.0, swell_width=6.0, ends=0.8, loose=0.7):
    """Digs a line into h: a sharp core in a wide soft valley. swell > 0 raises the skin on the left of the line as it runs,
    as beside a fold."""
    line = wander(smooth(points), loose)
    reach = max(width * 8, swell_width * 2.5 if swell else 0) / MM
    x0, x1 = np.searchsorted(U, [line[:, 0].min() - reach, line[:, 0].max() + reach])
    y0, y1 = np.searchsorted(V, [line[:, 1].min() - reach, line[:, 1].max() + reach])
    if x1 <= x0 or y1 <= y0:
        return
    uu, vv = np.meshgrid(U[x0:x1], V[y0:y1])
    best, at, sign = np.full(uu.shape, 1e9), np.zeros(uu.shape), np.zeros(uu.shape)
    n = len(line) - 1
    for i in range(n):
        a, b = line[i], line[i + 1]
        d = b - a
        l2 = d @ d + 1e-14
        t = np.clip(((uu - a[0]) * d[0] + (vv - a[1]) * d[1]) / l2, 0, 1)
        dx, dy = uu - a[0] - d[0] * t, vv - a[1] - d[1] * t
        dist = dx * dx + dy * dy
        near = dist < best
        best = np.where(near, dist, best)
        at = np.where(near, (i + t) / n, at)
        sign = np.where(near, np.sign(d[0] * dy - d[1] * dx), sign)
    r = np.sqrt(best) * MM
    # Deep in one place, hardly there in another, and thin where it is shallow.
    vary = 0.72 + 0.28 * np.sin(at * rng.uniform(6, 11) + rng.uniform(0, 6)) + 0.18 * np.sin(at * rng.uniform(17, 26) + rng.uniform(0, 6))
    fade = np.clip(np.sin(np.pi * at), 0, 1) ** ends * vary
    core = width * (0.55 + 0.45 * np.clip(fade, 0, 1))
    out = -depth * fade * (0.55 * np.exp(-(r / core) ** 1.3) + 0.45 * np.exp(-(r / (2.6 * width)) ** 2))
    out += depth * fade * lip * np.exp(-((r - 3.6 * width) / (1.9 * width)) ** 2)
    if swell:
        out += swell * np.sin(np.pi * at) * np.where(sign < 0, np.clip(r / 3.0, 0, 1) * np.exp(-(r / swell_width) ** 2), 0)
    h[y0:y1, x0:x1] += out

def bent(h, amount, cells=26):
    """Pushes the picture about by a few tenths of a millimetre, so that nothing looks drawn."""
    dy, dx = (noise(N, cells, 3) * amount / STEP for _ in range(2))
    y, x = np.mgrid[0:N, 0:N].astype(float)
    y, x = np.clip(y + dy, 0, N - 1.001), np.clip(x + dx, 0, N - 1.001)
    iy, ix = y.astype(int), x.astype(int)
    fy, fx = y - iy, x - ix
    return (h[iy, ix] * (1 - fx) + h[iy, ix + 1] * fx) * (1 - fy) + (h[iy + 1, ix] * (1 - fx) + h[iy + 1, ix + 1] * fx) * fy

def both(draw, spread=0.0016):
    """The same on both cheeks, but never a mirror image."""
    for side in (0, 1):
        def place(points):
            p = np.asarray(points, float) + rng.normal(size=(len(points), 2)) * spread
            return np.stack([1.0 - p[:, 0], p[:, 1]], 1) if side else p
        draw(place, side)

def patch(cu, cv, ru, rv, soft=0.6):
    """A soft ellipse, 1 in the middle."""
    r = np.sqrt(((U[None, :] - cu) / ru) ** 2 + ((V[:, None] - cv) / rv) ** 2)
    return 1 - np.clip((r - (1 - soft)) / soft, 0, 1) ** 2 * (3 - 2 * np.clip((r - (1 - soft)) / soft, 0, 1))

def pair(*a, **k):
    return np.maximum(patch(*a, **k), patch(1 - a[0], *a[1:], **k))

def creases(cells, stretch):
    """Skin like thin paper: a net of small ridges."""
    n = noise(N, cells, 3, stretch)
    return 1 - np.abs(n) * 2.6

# ---------------------------------------------------------------- the face

EYE = np.array([0.3985, 0.2865])       # outer corner of the right eye

def clear():
    """1 everywhere but on the rims of the lids and on the lips, which move a lot."""
    c = np.ones((N, N))
    for s in (0.427, 0.573):
        c *= 1 - np.clip(1.35 - np.sqrt(((U[None, :] - s) / 0.0245) ** 2 + ((V[:, None] - 0.2845) / 0.0165) ** 2), 0, 0.25) / 0.25
    lips = np.sqrt(((U[None, :] - 0.5) / 0.050) ** 2 + ((V[:, None] - 0.4055) / 0.0165) ** 2)
    return c * (1 - 0.85 * np.clip(1.3 - lips, 0, 0.3) / 0.3)

def fan(h, place, angles, length, depth, width):
    """Rays from the corner of the eye, bent down at the end by the weight of the cheek."""
    for deg in angles:
        a = np.radians(deg + rng.uniform(-5, 5))
        ray = np.array([-np.cos(a), np.sin(a)])
        long = length * rng.uniform(0.6, 1.2) * (1.0 - 0.3 * abs(deg - 8) / 50.0) / MM
        start = EYE + ray * rng.uniform(3.5, 7.0) / MM
        droop = np.array([0, (0.16 if deg > -5 else -0.05) * long])
        furrow(h, place([start, start + ray * long * 0.5 + droop * 0.3, start + ray * long + droop]), depth * rng.uniform(0.55, 1.1), width * rng.uniform(0.8, 1.2), loose=1.2, ends=0.7)

def across(h, y, depth, width, pieces):
    """A line over the forehead, in pieces that overlap, that follows the brows."""
    cuts = np.sort(np.concatenate([[0.392 + rng.uniform(0, 0.03)], 0.5 + rng.uniform(-0.055, 0.055, pieces - 1), [0.608 - rng.uniform(0, 0.03)]]))
    lift = rng.uniform(-0.0010, 0.0010)
    for a, b in zip(cuts[:-1], cuts[1:]):
        a, b = a - rng.uniform(0.002, 0.016), b + rng.uniform(0.002, 0.016)
        xs = np.linspace(a, b, 5)
        arch = -0.0040 * np.cos((np.abs(xs - 0.5) - 0.055) / 0.055 * 1.7)
        lift = -lift + rng.normal() * 0.0008
        furrow(h, np.stack([xs, y + arch + lift + rng.normal(size=5) * 0.0005], 1), depth * rng.uniform(0.6, 1.1), width, lip=0.42, loose=1.0)

def threads(h, place, a, b, count, spread, depth, width, loose=1.0):
    """Many fine lines side by side between two curves: the grain of old skin."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    for _ in range(count):
        k = rng.uniform(0, 1)
        line = a * (1 - k) + b * k
        cut = np.sort(rng.uniform(0, 1, 2))
        if cut[1] - cut[0] < 0.25:
            cut = np.array([max(cut[0] - 0.2, 0), min(cut[1] + 0.2, 1)])
        s = smooth(line, 12)
        s = s[int(cut[0] * (len(s) - 1)):int(cut[1] * (len(s) - 1)) + 1][::4]
        if len(s) > 2:
            furrow(h, place(s + rng.normal(size=2) * spread), depth * rng.uniform(0.4, 1.0), width * rng.uniform(0.7, 1.2), loose=loose)

def fine():
    h = np.zeros((N, N))
    def side(place, _):
        fan(h, place, (-32, -16, -2, 14, 28, 44), 13, 0.26, 0.42)
        threads(h, place, [(0.4500, 0.3035), (0.430, 0.3080), (0.4060, 0.3035)], [(0.4420, 0.3150), (0.425, 0.3210), (0.4000, 0.3130)], 9, 0.0008, 0.15, 0.36, 0.8)
        furrow(h, place([(0.4585, 0.2975), (0.4515, 0.3065), (0.443, 0.3140), (0.432, 0.3190)]), 0.24, 0.8)
        furrow(h, place([(0.4630, 0.338), (0.4545, 0.350), (0.4475, 0.366), (0.4430, 0.383), (0.4405, 0.394)]), 0.34, 0.9, swell=0.40, swell_width=8, loose=0.5)
        furrow(h, place([(0.4860, 0.2375), (0.4882, 0.2470), (0.4875, 0.2565)]), 0.22, 0.6, loose=0.8)
        furrow(h, place([(0.4487, 0.4100), (0.4450, 0.419), (0.4438, 0.427)]), 0.18, 0.7)
    both(side)
    for y, d in ((0.1770, 0.16), (0.1955, 0.25), (0.2145, 0.22)):
        across(h, y, d, 0.62, 3)
    h += 0.040 * blur(creases(150, (1.0, 1.6)), 0.8) * np.clip(pair(0.392, 0.300, 0.050, 0.042) + 0.35 * pair(0.40, 0.37, 0.07, 0.07), 0, 1)
    return bent(h, 0.32) * clear()

def deep():
    h = np.zeros((N, N))
    for y, d in ((0.1630, 0.26), (0.1785, 0.42), (0.1960, 0.50), (0.2130, 0.46), (0.2275, 0.24)):
        across(h, y, d, 0.85, int(rng.integers(2, 4)))
        across(h, y + rng.uniform(0.005, 0.009), d * 0.35, 0.50, 4)
    def side(place, _):
        fan(h, place, (-50, -36, -22, -10, 2, 13, 25, 37, 50, 62), 19, 0.36, 0.55)
        # Beside the nose down to the corner of the mouth, with the cheek hanging over it.
        furrow(h, place([(0.4650, 0.330), (0.4575, 0.343), (0.4490, 0.359), (0.4425, 0.377), (0.4385, 0.395), (0.4375, 0.410)]), 0.85, 1.15, lip=0.1, swell=1.6, swell_width=12, ends=0.6, loose=0.5)
        furrow(h, place([(0.4400, 0.372), (0.4355, 0.388), (0.4335, 0.404)]), 0.28, 0.7)
        furrow(h, place([(0.4490, 0.4095), (0.4435, 0.421), (0.4405, 0.435), (0.4410, 0.449)]), 0.62, 1.1, lip=0.1, swell=0.9, swell_width=9, ends=0.6, loose=0.6)
        # The bag under the eye and the rim below it.
        furrow(h, place([(0.4590, 0.2980), (0.4500, 0.3095), (0.4370, 0.3175), (0.4200, 0.3200), (0.4050, 0.3150)]), 0.50, 1.2, lip=0.1, loose=0.6)
        threads(h, place, [(0.4540, 0.3000), (0.4300, 0.3060), (0.4080, 0.3040)], [(0.4400, 0.3270), (0.4200, 0.3330), (0.3960, 0.3240)], 16, 0.0008, 0.20, 0.40, 1.0)
        # The cheek folds like cloth: long soft lines from the cheekbone to the jaw, finer ones between.
        for k in range(3):
            x = 0.4150 - 0.0160 * k
            furrow(h, place([(x + 0.007, 0.350 + 0.010 * k), (x - 0.001, 0.378 + 0.006 * k), (x - 0.002, 0.410), (x + 0.006, 0.438 - 0.003 * k)]), 0.34 - 0.06 * k, 0.8, lip=0.35, loose=1.6)
        threads(h, place, [(0.4240, 0.3500), (0.4150, 0.3850), (0.4190, 0.4350)], [(0.3650, 0.3450), (0.3560, 0.3850), (0.3700, 0.4400)], 26, 0.0015, 0.17, 0.45, 1.8)
        threads(h, place, [(0.3300, 0.3200), (0.3260, 0.3600), (0.3330, 0.4150)], [(0.3070, 0.3250), (0.3050, 0.3600), (0.3120, 0.4100)], 8, 0.0010, 0.24, 0.6, 1.2)
        # Between the brows.
        furrow(h, place([(0.4835, 0.2310), (0.4875, 0.2430), (0.4872, 0.2550), (0.4845, 0.2630)]), 0.52, 0.95, lip=0.35, loose=0.8)
        furrow(h, place([(0.4760, 0.2330), (0.4800, 0.2420), (0.4805, 0.2510)]), 0.24, 0.7, loose=0.6)
        # Over the upper lip, and a few below the lower one.
        for k in range(8):
            x = 0.4945 - 0.0060 * k + rng.uniform(-0.0016, 0.0016)
            top = 0.3690 + 0.0014 * k + rng.uniform(0, 0.005)
            furrow(h, place([(x - 0.0010 * k, top), (x, 0.3805), (x + 0.0008, 0.3880 + 0.0014 * k)]), 0.24 * rng.uniform(0.3, 1.1), 0.46, lip=0.4, loose=0.6)
        for k in range(5):
            x = 0.4900 - 0.0080 * k + rng.uniform(-0.002, 0.002)
            furrow(h, place([(x, 0.4235), (x - 0.0008, 0.4300), (x - 0.0020, 0.4350)]), 0.15 * rng.uniform(0.4, 1.1), 0.5, loose=0.6)
        # The upper lid folds twice.
        furrow(h, place([(0.4500, 0.2675), (0.4320, 0.2600), (0.4130, 0.2640), (0.4000, 0.2740)]), 0.34, 0.7, loose=0.5)
        # From the chin along the jaw.
        furrow(h, place([(0.4460, 0.4550), (0.4330, 0.4680), (0.4150, 0.4760)]), 0.36, 1.5, lip=0.1)
    both(side)
    furrow(h, [(0.4850, 0.2705), (0.5000, 0.2725), (0.5150, 0.2700)], 0.32, 0.8)
    furrow(h, [(0.4720, 0.4335), (0.4860, 0.4365), (0.5000, 0.4375), (0.5150, 0.4362), (0.5285, 0.4330)], 0.42, 1.4, lip=0.2)
    # The neck: rings that come and go, and two cords from the chin down.
    for y, d in ((0.5170, 0.35), (0.5400, 0.55), (0.5660, 0.62), (0.5950, 0.45)):
        cuts = [0.5 - rng.uniform(0.16, 0.24), 0.5 + rng.uniform(-0.05, 0.05), 0.5 + rng.uniform(0.16, 0.24)]
        for a, b in zip(cuts[:-1], cuts[1:]):
            xs = np.linspace(a - 0.02, b + 0.02, 6)
            furrow(h, np.stack([xs, y + rng.normal() * 0.003 + 0.010 * np.cos((xs - 0.5) * 11) - 0.010 + rng.normal(size=6) * 0.0016], 1), d * rng.uniform(0.6, 1.1), 1.4, lip=0.45, ends=0.6, loose=2.5)
    for x, s in ((0.4650, 1), (0.5345, -1)):
        furrow(h, [(x + 0.002, 0.508), (x, 0.535), (x - 0.004 * s, 0.570), (x - 0.010 * s, 0.610)], -0.75, 2.6, lip=0.1, loose=1.5)
    # Thin skin on the cheeks, round the eyes and on the neck.
    h += 0.085 * blur(creases(130, (0.9, 1.6)), 0.8) * np.clip(pair(0.392, 0.315, 0.062, 0.060) + 0.6 * pair(0.390, 0.395, 0.080, 0.085) + 0.4 * patch(0.5, 0.20, 0.12, 0.05), 0, 1)
    h += 0.11 * blur(creases(90, (0.7, 1.9)), 1.0) * np.clip(patch(0.5, 0.575, 0.26, 0.085), 0, 1)
    h += 0.08 * blur(noise(N, 130, 2), 1.2) * patch(0.5, 0.462, 0.040, 0.026)
    return bent(h, 0.45) * clear()

def pack(h, shade):
    """Slopes and the shade that collects in a furrow."""
    h = blur(h, 0.45)
    rim = np.minimum(np.arange(N), N - 1 - np.arange(N))
    h = h * np.clip(np.minimum(rim[:, None], rim[None, :]) / 60.0, 0, 1)
    gy, gx = np.gradient(h, STEP)
    dark = np.clip((blur(h, 2.5 / STEP) - h) / shade, 0, 1)
    # Green points up the face and rows run down it.
    return np.dstack([-gx / SLOPE * 0.5 + 0.5, gy / SLOPE * 0.5 + 0.5, dark])

def save(rgb, path, mode, quality=93):
    im = Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8))
    im.save(path, "WEBP", quality=quality, method=6, lossless=mode != 2, exact=True)
    with open(path + ".import", "w") as f:
        f.write(IMPORT.format(name=os.path.basename(path), mode=mode))
    print("%-20s %4d KB" % (os.path.basename(path), os.path.getsize(path) // 1024))

# ---------------------------------------------------------------- slow changes and grain

def shape(path, n=256):
    """Where grey starts, and how the face sinks."""
    u, v = np.meshgrid((np.arange(n) + 0.5) / n, (np.arange(n) + 0.5) / n)
    m = np.abs(u - 0.5)
    blob = lambda cu, cv, ru, rv: np.exp(-(((m - (0.5 - cu)) / ru) ** 2 + ((v - cv) / rv) ** 2))
    # Temples and sideburns, then the hairline, then the crown; the back of the head keeps its colour longest.
    onset = 0.34 + 0.62 * blob(0.315, 0.27, 0.060, 0.115) + 0.30 * blob(0.40, 0.155, 0.075, 0.050) - 0.20 * np.clip((m - 0.30) / 0.2, 0, 1)
    onset += 0.38 * np.exp(-((m / 0.055) ** 2 + ((v - 0.480) / 0.05) ** 2))         # the chin goes first in a beard
    onset += 0.05 * blob(0.455, 0.405, 0.03, 0.05)
    line = 0.2445 + 1.9 * (m - 0.055) ** 2 * np.where(m > 0.055, 1.7, 1.0)
    brows = np.clip((0.0165 - np.abs(v - line)) / 0.003, 0, 1) * (m > 0.008) * (m < 0.125)
    onset = onset + (0.10 - onset) * brows                                         # they go late
    sink = blob(0.425, 0.418, 0.040, 0.050) + 0.7 * blob(0.40, 0.345, 0.040, 0.030) + 0.8 * np.exp(-((m / 0.045) ** 2 + ((v - 0.495) / 0.030) ** 2))
    out = 1.0 * blob(0.415, 0.452, 0.022, 0.022) + 0.50 * blob(0.428, 0.311, 0.018, 0.009) + 0.45 * np.exp(-((m / 0.05) ** 2 + ((v - 0.515) / 0.026) ** 2))
    out -= 0.75 * blob(0.385, 0.375, 0.026, 0.040) + 0.45 * blob(0.345, 0.235, 0.028, 0.045) + 0.55 * np.exp(-((m / 0.048) ** 2 + ((v - 0.392) / 0.010) ** 2))
    out *= np.clip((0.30 - m) / 0.08, 0, 1)
    save(np.dstack([onset, np.clip(sink, 0, 1) * np.clip((0.30 - m) / 0.08, 0, 1), out * 0.5 + 0.5]), path, 0)

def grain(path, n=512):
    """Spots of many sizes; their value says how old one has to be."""
    y, x = np.mgrid[0:n, 0:n]
    spots = np.zeros((n, n))
    rough = noise(n, 60, 2, tile=True)
    for i in range(150):
        cx, cy, r = rng.uniform(0, n), rng.uniform(0, n), 2.2 + rng.gamma(1.6, 2.0)
        dx, dy = (x - cx + n / 2) % n - n / 2, (y - cy + n / 2) % n - n / 2
        a, e = rng.uniform(0, np.pi), rng.uniform(0.6, 1.0)
        d = np.sqrt((dx * np.cos(a) + dy * np.sin(a)) ** 2 + ((dy * np.cos(a) - dx * np.sin(a)) / e) ** 2) / r + rough * 0.35
        spots = np.maximum(spots, np.clip(1.25 - d, 0, 1) ** 0.8 * rng.uniform(0.35, 1.0))
    strands = noise(n, 90, 3, tile=True)
    mottle = noise(n, 9, 4, tile=True)
    fold = 1 - np.abs(noise(n, 34, 3, tile=True)) * 2.4
    to = lambda a, s: np.clip(a * s + 0.5, 0, 1)
    save(np.dstack([spots, to(strands, 0.5), to(mottle, 0.55), np.clip(fold * 0.5 + 0.5, 0, 1)]), path, 2)

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    save(np.vstack([pack(fine(), 0.22), pack(deep(), 0.65)]), os.path.join(a.out, "lines.webp"), 2)
    shape(os.path.join(a.out, "shape.webp"))
    grain(os.path.join(a.out, "grain.webp"))
