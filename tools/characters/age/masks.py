#!/usr/bin/env python3
"""Where an avatar has hair and where skin, so that each can age in its own way.

    python3 -I masks.py --game GAME --dump DIR [--id a,b] [--out DIR] [--sheet FILE.png]

The head texture of an avatar holds skin, hair, brows, beard and sometimes a cap in one picture. All heads share one UV
layout, so the place says what is likely and the colour decides. DIR comes from dump.gd. Writes into GAME/characters/age/ or --out:
  masks/<id>.webp      R hair, G skin, B brightness of the hair round about (square root)
  hands/<id>.webp      RG slope and B shade of the back of the hands, for the square of the body texture that index.json names
  index.json           what the game needs to know about each avatar
Everything that is not hair and not skin (caps, ribbons, glasses, eyes) stays as it is. Needs pillow and numpy.
"""
import argparse, glob, json, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))     # -I leaves it out
from lines import IMPORT, SLOPE, blur, noise

N = 1024
V, U = (np.mgrid[0:N, 0:N] + 0.5) / N
M = np.abs(U - 0.5)                    # distance from the middle of the face

## Outlines that several heads share: a curly bun, a knot, and the two bands round a tail.
BUN = [(0.125, 0.66), (0.24, 0.685), (0.33, 0.73), (0.38, 0.795), (0.50, 0.825), (0.60, 0.83), (0.63, 0.785), (0.69, 0.72), (0.76, 0.675), (0.85, 0.655), (1, 0.64), (1, 1), (0.125, 1)]
KNOT = [(0.51, 0.88), (0.56, 0.84), (0.62, 0.77), (0.70, 0.71), (0.80, 0.70), (1, 0.72), (1, 1), (0.50, 1)]
BANDS = [[(0.685, 0.70), (0.81, 0.70), (0.83, 0.74), (0.815, 0.79), (0.77, 0.785), (0.69, 0.765)], [(0.915, 0.59), (1, 0.585), (1, 0.75), (0.95, 0.73), (0.92, 0.66)]]

## What colour and place cannot tell. "not": squares (u0, v0, u1, v1) with something that is no hair. "bald": no hair on the head.
## "tail": outline of what is all hair below the neck. "locks": squares where dark is hair, also over the forehead. "cloth": outlines of what
## is neither hair nor skin. "scarf": nor is anything that has no colour. "ribbon": there is a yellow one at the top.
## "cap": (v, m) above v it covers what is further than m from the middle. "hair": squares that show how the hair looks, where the usual places do not.
HINTS = {
    "business_male_04": {"bald": True},
    "chef_female_01": {"not": [(0, 0, 1, 0.178), (0.6, 0.68, 1, 1)], "hair": [(0, 0.24, 0.22, 0.50), (0.78, 0.24, 1, 0.50)],
        "locks": [(0.28, 0.178, 0.72, 0.262), (0, 0.25, 0.30, 0.60), (0.70, 0.25, 1, 0.60)]},
    "delivery_male_01": {"beard": True, "cap": [(0.175, 0.0), (0.195, 0.075), (0.22, 0.105), (0.25, 0.13), (0.29, 0.15), (0.33, 0.165), (0.365, 0.225)]},
    "pilot_male_01": {"not": [(0.4, 0.64, 1, 1), (0, 0, 1, 0.155)]},
    "security_male_01": {"not": [(0.3, 0.6, 1, 1)]},
    "wood_male_01": {"beard": True, "not": [(0, 0, 0.34, 0.235), (0.66, 0, 1, 0.235), (0.15, 0.68, 1, 1), (0, 0.60, 0.30, 1)]},
    "medical_male_01": {"beard": True},
    "medical_female_01": {"ribbon": True, "tail": BUN},
    "medical_female_02": {"tail": [(0.47, 0.90), (0.50, 0.862), (0.54, 0.82), (0.62, 0.80), (0.80, 0.79), (0.81, 0.70), (0.86, 0.64), (0.91, 0.60), (1, 0.60), (1, 1), (0.47, 1)]},
    "medical_female_03": {"tail": KNOT},
    "security_female_01": {"tail": [(0.47, 0.90), (0.54, 0.84), (0.60, 0.785), (0.68, 0.715), (0.80, 0.68), (0.88, 0.63), (0.95, 0.585), (1, 0.585), (1, 1), (0.46, 1)], "cloth": BANDS},
    "business_female_02": {"tail": [(0.11, 0.66), (0.20, 0.645), (0.30, 0.69), (0.50, 0.72), (0.72, 0.69), (0.80, 0.65), (0.86, 0.632), (0.94, 0.613), (1, 0.62), (1, 1), (0.11, 1)]},
    "business_female_01": {"tail": [(0.125, 0.63), (0.22, 0.63), (0.33, 0.74), (0.42, 0.795), (0.52, 0.83), (0.55, 0.785), (0.61, 0.745), (0.67, 0.69),
        (0.76, 0.64), (0.86, 0.615), (1, 0.615), (1, 1), (0.125, 1)], "cloth": [[(0.1, 0.6), (0.205, 0.6), (0.205, 0.83), (0.1, 0.83)]]},
    "business_female_03": {"locks": [(0.36, 0.12, 0.64, 0.262), (0, 0.45, 0.30, 0.62), (0.70, 0.45, 1, 0.62)]},
    "business_male_05": {"beard": True},
    "female_adult_01": {"tail": [(0.47, 0.86), (0.54, 0.845), (0.62, 0.775), (0.70, 0.72), (0.77, 0.655), (0.86, 0.64), (0.93, 0.605), (1, 0.62), (1, 1), (0.46, 1)], "cloth": BANDS},
    "female_adult_04": {"tail": [(0.64, 0.80), (0.75, 0.745), (0.76, 0.70), (0.80, 0.655), (1, 0.625), (1, 1), (0.64, 1)]},
    "female_adult_06": {"bald": True, "scarf": True},
    "female_adult_11": {"ribbon": True, "tail": BUN},
    "female_adult_12": {"locks": [(0.36, 0.12, 0.64, 0.262)], "tail": [(0.49, 0.88), (0.51, 0.85), (0.58, 0.80), (0.66, 0.76), (0.73, 0.70), (0.80, 0.675),
        (0.92, 0.685), (1, 0.72), (1, 1), (0.49, 1)], "cloth": [[(0.28, 0.77), (0.45, 0.77), (0.45, 0.92), (0.28, 0.92)]]},
    "female_adult_13": {"tail": [(0.62, 0.88), (0.66, 0.78), (0.73, 0.70), (0.80, 0.675), (1, 0.66), (1, 1), (0.60, 1)]},
    "female_adult_15": {"tail": [(0.11, 0.66), (0.23, 0.66), (0.31, 0.71), (0.36, 0.775), (0.42, 0.80), (0.50, 0.815), (0.57, 0.80), (0.61, 0.755), (0.68, 0.71),
        (0.78, 0.665), (0.90, 0.62), (1, 0.595), (1, 1), (0.30, 1), (0.30, 0.87), (0.20, 0.87), (0.125, 0.80)]},
    "male_adult_04": {"beard": True},
    "male_adult_09": {"tail": [(0.53, 0.90), (0.60, 0.79), (0.67, 0.77), (0.68, 0.71), (0.77, 0.645), (0.88, 0.64), (1, 0.66), (1, 1), (0.50, 1)]},
    "male_adult_15": {"beard": True, "cloth": [[(0.10, 0.635), (0.34, 0.637), (0.42, 0.655), (0.58, 0.655), (0.68, 0.637), (1, 0.637), (1, 1), (0.10, 1)]]},
    "pilot_female_01": {"tail": KNOT},
    "female_adult_09": {"tail": [(0.505, 0.88), (0.56, 0.832), (0.612, 0.785), (0.655, 0.735), (0.74, 0.70), (1, 0.70), (1, 1), (0.50, 1)]},
    "medical_male_03": {"beard": True},
    "male_adult_05": {"beard": True},
}

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def inside(points):
    im = Image.new("L", (N, N))
    ImageDraw.Draw(im).polygon([(u * N, v * N) for u, v in points], fill=255)
    return np.asarray(im) > 0

def features(rgb):
    lum = rgb.mean(-1)
    chroma = rgb / (rgb.sum(-1, keepdims=True) + 0.08)
    rough = np.sqrt(np.maximum(blur(lum * lum, 5) - blur(lum, 5) ** 2, 0)) / (blur(lum, 5) + 0.05)
    return np.dstack([np.log(lum + 0.03) * 1.2, chroma[..., 0] * 14, chroma[..., 2] * 14, np.minimum(rough, 0.5) * 7])

def clusters(x, k=3):
    """k-means with a fixed start, then a Gaussian for each cluster."""
    order = np.argsort(x[:, 0])
    c = x[order[(np.linspace(0.1, 0.9, k) * len(x)).astype(int)]]
    for _ in range(12):
        who = np.argmin(((x[:, None] - c[None]) ** 2).sum(-1), 1)
        c = np.array([x[who == i].mean(0) if (who == i).any() else c[i] for i in range(k)])
    return [(c[i], x[who == i].std(0) + 0.16) for i in range(k) if (who == i).sum() > len(x) * 0.02]

def likely(f, model):
    best = np.full(f.shape[:2], -1e9)
    for mean, dev in model:
        best = np.maximum(best, -0.5 * (((f - mean) / dev) ** 2).sum(-1) - np.log(dev).sum())
    return best

def head(aid, folder):
    im = Image.open(os.path.join(folder, "head_col.webp")).convert("RGB").resize((N, N), Image.LANCZOS)
    rgb = np.asarray(im).astype(np.float64) / 255
    hint = HINTS.get(aid, {})
    dark = Image.fromarray(np.asarray(im).max(-1)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.MinFilter(15))
    empty = np.asarray(dark) < 9
    small = islands(empty[2::4, 2::4])      # black hair has holes that are as dark as the empty places
    empty &= ~np.kron((small > 0) & (small < 700), np.ones((4, 4), bool))
    whole = piece(~empty)
    lum = rgb.mean(-1)
    f = features(rgb)
    # The oval of the face is skin, whatever its colour; far up and out it is hair.
    face = 1 - smoothstep(0.75, 1.15, np.sqrt((M / 0.150) ** 2 + ((V - 0.315) / 0.150) ** 2))
    flesh = (face > 0.6) & (V > 0.19) & ~((V > 0.225) & (V < 0.30)) & ~((M < 0.06) & (V > 0.33) & (V < 0.44)) & (V < 0.37)
    neck = (V > 0.545) & (V < 0.575) & (M < 0.10)
    top = np.zeros((N, N), bool)
    top[(M > 0.30) & (V > 0.03) & (V < 0.24)] = True
    lower = (V > 0.58) & ~whole
    ban = np.zeros((N, N), bool)
    for u0, v0, u1, v1 in hint.get("not", []):
        ban |= (U > u0) & (U < u1) & (V > v0) & (V < v1)
    for points in hint.get("cloth", []):
        ban |= inside(points)
    for v, m in hint.get("cap", []):
        ban |= (V < v) & (M > m)
    # The inside of the mouth and the balls are in the corner below; in the face the lids leave a hole.
    eyes = (V > 0.60) & (U < 0.125) | (V > 0.78) & (U < 0.225) | (np.hypot(U - 0.262, V - 0.93) < 0.09) | (np.sqrt(((M - 0.0725) / 0.0245) ** 2 + ((V - 0.2845) / 0.0125) ** 2) < 1)
    for u0, v0, u1, v1 in hint.get("hair", []):
        top |= (U > u0) & (U < u1) & (V > v0) & (V < v1)
    seeds = top & ~ban & ~empty
    if seeds.sum() < 4000:                  # a hat covers it: what shows at the sides
        sides = (M > 0.19) & (V > 0.25) & (V < 0.42) & ~ban & ~empty
        seeds = sides & (lum < np.quantile(lum[sides], 0.25))
    skin_model = clusters(f[flesh | neck][::7])
    hair = np.zeros((N, N))
    if not hint.get("bald"):
        hair_model = clusters(f[seeds][::7])
        odds = likely(f, hair_model) - likely(f, skin_model)
        place = 5.0 * smoothstep(0.17, 0.30, M) * smoothstep(0.45, 0.33, V) + 4.0 * smoothstep(0.17, 0.06, V) - 14.0 * face - 6.0 * smoothstep(0.47, 0.56, V) * (V < 0.6)
        ear = np.exp(-(((M - 0.247) / 0.028) ** 2 + ((V - 0.355) / 0.055) ** 2))
        place = place - 7.0 * ear
        # On light skin, dark is hair, whatever else its colour says.
        tone = np.median(lum[flesh])
        place = place + 9.0 * smoothstep(0.45, 0.70, 1 - blur(lum, 2) / tone) * (tone > 0.35) * smoothstep(0.50, 0.44, V) * (1 - ear)
        score = blur(np.clip(odds, -12, 12), 1.5) + place
        hair = smoothstep(-2.0, 2.5, score)
        hair = hair * smoothstep(0.56, 0.54, V)
        # A piece of its own down there is a bun or a tail.
        hair = np.where(lower, smoothstep(0.22, 0.38, blur(lum, 2) / np.median(lum[seeds])), hair)
        if "tail" in hint:
            tail = inside(hint["tail"])
            hair, lower = np.where(tail, 1, hair), lower | tail
        for u0, v0, u1, v1 in hint.get("locks", []):
            hair = np.where((U > u0) & (U < u1) & (V > v0) & (V < v1), np.maximum(hair, smoothstep(0.35, 0.60, 1 - blur(lum, 1) / tone)), hair)
    # What is far from the colour of hair altogether: ribbons, metal, plastic.
    alien = (rgb[..., 2] < rgb[..., 0] * 0.42) & (lum > 0.22) & (V < 0.12) & hint.get("ribbon", False) | (f[..., 1] < np.median(f[flesh][:, 1]) - 2.4) & (rgb[..., 1] > rgb[..., 0] * 1.12) & (lum > 0.12)
    if hint.get("scarf"):
        alien |= (rgb.max(-1) - rgb.min(-1) < 0.13 * rgb.max(-1) + 0.01) & ~(face > 0.7)
    alien = np.asarray(Image.fromarray((alien * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(2))) / 255.0
    hair = hair * (1 - alien)
    # Brows and beard: darker than the skin next to them, or grey where skin is red.
    skin_lum = smooth_skin(lum, (hair < 0.2) & ~empty & ~eyes & (lum > np.median(lum[flesh]) * 0.72))
    dark = smoothstep(0.16, 0.52, 1 - lum / np.maximum(skin_lum, 0.02))
    warm = (rgb[..., 0] - rgb[..., 2]) / (lum + 0.05)
    grey = smoothstep(0.35, 0.65, 1 - warm / np.maximum(smooth_skin(warm, (hair < 0.2) & ~empty & (face > 0.5) & (V < 0.35)), 0.05))
    line = 0.2445 + 1.9 * (M - 0.055) ** 2 * np.where(M > 0.055, 1.7, 1.0)
    brow = (1 - smoothstep(0.008, 0.0135, np.abs(V - line))) * smoothstep(0.014, 0.022, M) * (1 - smoothstep(0.105, 0.120, M))
    lips = 1 - smoothstep(0.9, 1.15, np.sqrt((M / 0.052) ** 2 + ((V - 0.4055) / 0.019) ** 2))
    nose = (1 - smoothstep(0.034, 0.044, M)) * (1 - smoothstep(0.358, 0.366, V))
    beard = smoothstep(0.350, 0.375, V + 0.35 * np.maximum(M - 0.10, 0)) * (1 - smoothstep(0.50, 0.56, V)) * (1 - smoothstep(0.18, 0.23, M)) * (1 - lips) * (1 - nose)
    beard = np.maximum(beard, smoothstep(0.17, 0.19, M) * (1 - smoothstep(0.225, 0.24, M)) * smoothstep(0.26, 0.29, V) * (1 - smoothstep(0.42, 0.45, V)))
    extra = brow * dark
    # The shade under a shaven chin is no beard.
    full = (dark * grey)[(M < 0.045) & (V > 0.43) & (V < 0.465)].mean() > 0.30
    if hint.get("beard", full):
        extra = np.maximum(extra, beard * np.maximum(dark, grey * 0.9))
    hair = np.maximum(hair, extra)
    hair = np.where(ban | eyes | empty, 0, hair)
    skin = np.where(ban | eyes | empty | lower, 0, (1 - hair) * (1 - alien))
    if not hint.get("bald"):
        skin = skin * smoothstep(3.5, 1.0, -likely(f, skin_model) * 0.12 - 2.0 * face)
    return hair, skin, around(lum, hair)

def piece(solid):
    """The part of the texture that hangs together with the middle of the face."""
    im = Image.fromarray((solid * 255).astype(np.uint8)).copy()
    ImageDraw.floodfill(im, (N // 2, int(N * 0.31)), 128)
    return np.asarray(im) == 128

def smooth_skin(x, where):
    w = where.astype(float)
    return blur(x * w, 26) / np.maximum(blur(w, 26), 1e-3) * (blur(w, 26) > 1e-3) + (x[where].mean() if where.any() else 0.4) * (blur(w, 26) <= 1e-3)

def around(lum, hair):
    """Mean brightness of the hair near each place, in linear light."""
    lin = lum ** 2.2
    w = hair ** 2 + 1e-6
    return np.sqrt(np.clip(blur(lin * w, 14) / blur(w, 14), 0, 1))

def strands(folder):
    """The cut-out strips of hair. Their mask is hair unless it is a ribbon; lashes are small and stay dark."""
    im = Image.open(os.path.join(folder, "opacity_col.webp")).convert("RGBA").resize((N // 2, N // 2), Image.LANCZOS)
    a = np.asarray(im).astype(np.float64) / 255
    rgb, solid = a[..., :3], a[..., 3] > 0.3
    lum = rgb.mean(-1)
    ribbon = (rgb[..., 1] > rgb[..., 0] * 1.05) & (lum > 0.10)
    ribbon = blur(ribbon.astype(float), 2) > 0.15
    size = islands(solid)
    hair = np.where(ribbon | (size < 900), 0.0, 1.0)
    grown = np.asarray(Image.fromarray((np.where(solid, hair, 0) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))) / 255.0
    hair = np.where(solid, hair, grown)
    lin, w = lum ** 2.2, solid * hair + 1e-6
    return np.dstack([hair, np.zeros_like(hair), np.sqrt(np.clip(blur(lin * w, 12) / blur(w, 12), 0, 1))])

def islands(solid):
    """Number of pixels of the piece that each solid pixel belongs to."""
    label = np.where(solid, np.arange(solid.size).reshape(solid.shape), -1)
    while True:
        new = label.copy()
        for axis in (0, 1):
            for back in (False, True):
                l = np.flip(new, axis) if back else new
                l = np.moveaxis(l, axis, 0).copy()
                for i in range(1, len(l)):
                    l[i] = np.where((l[i] >= 0) & (l[i - 1] > l[i]), l[i - 1], l[i])
                l = np.moveaxis(l, 0, axis)
                new = np.flip(l, axis) if back else l
        if (new == label).all():
            break
        label = new
    count = np.bincount(label[label >= 0], minlength=solid.size)
    return np.where(solid, count[np.maximum(label, 0)], 0)

# ---------------------------------------------------------------- hands

def raster(verts, faces, values, rect, n):
    """Draws triangles of the body into the square of its texture that holds a hand."""
    out = np.zeros((n, n, values.shape[1]))
    hit = np.zeros((n, n), bool)
    uv = np.stack([np.minimum(verts[:, 0], 1 - verts[:, 0]), verts[:, 1]], 1)
    uv = (uv - rect[:2]) / rect[2:] * n - 0.5
    for f in faces:
        a, b, c = uv[f]
        lo, hi = np.floor(uv[f].min(0) - 1).astype(int), np.ceil(uv[f].max(0) + 1).astype(int)
        lo, hi = np.maximum(lo, 0), np.minimum(hi, n - 1)
        if (hi < lo).any():
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        s = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / det
        t = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / det
        r = 1 - s - t
        near = (s > -0.03) & (t > -0.03) & (r > -0.03)
        v = r[..., None] * values[f[0]] + s[..., None] * values[f[1]] + t[..., None] * values[f[2]]
        out[y[near], x[near]] = v[near]
        hit[y[near], x[near]] = True
    return out, hit

def spread(x, hit, steps=10):
    """Lets the picture run over the edges of the islands."""
    w = hit.astype(float)
    a = x * w[..., None]
    for r in (1, 2, 4, 8)[:max(1, steps // 3)]:
        b = blur(w, r)
        fill = np.dstack([blur(a[..., i], r) for i in range(a.shape[-1])]) / np.maximum(b, 1e-4)[..., None]
        new = (w < 0.5) & (b > 1e-3)
        a = np.where(new[..., None], fill, a)
        w = np.where(new, 1.0, w)
    return a, w > 0.5

def hands(aid, folder, dump, n=384):
    """The back of an old hand: tendons, veins that cross them, folds over every joint. Measured on the rest pose, drawn into
    the texture. None for somebody with gloves."""
    d = json.load(open(os.path.join(dump, aid + ".json")))
    joint = lambda name: np.array(d["joints"]["Bip01 R " + name]) * 1000
    pos = np.array([v[:3] for v in d["verts"]]) * 1000
    nor = np.array([v[3:6] for v in d["verts"]])
    uv = np.array([v[6:8] for v in d["verts"]])
    hand = np.array([v[8] for v in d["verts"]])
    part = [v[9] for v in d["verts"]]
    tex = np.asarray(Image.open(os.path.join(folder, "body_srm.webp")).convert("RGB")).astype(float)[..., 2] / 255
    k = tex.shape[0]
    flesh = tex[np.clip((uv[:, 1] * k).astype(int), 0, k - 1), np.clip((uv[:, 0] * k).astype(int), 0, k - 1)] > 0.4
    right = np.array(["Bip01 R" in p for p in part])
    mine = right & (hand > 0.5)
    if (flesh & mine).sum() < mine.sum() * 0.35:
        return None, None
    m = mine & flesh
    folded = np.stack([np.minimum(uv[:, 0], 1 - uv[:, 0]), uv[:, 1]], 1)
    lo, hi = np.maximum(np.quantile(folded[m], 0.004, 0) - 0.006, 0), np.minimum(np.quantile(folded[m], 0.996, 0) + 0.006, 1)
    rect = np.concatenate([lo, hi - lo])
    faces = np.array(d["faces"]).reshape(-1, 3)
    faces = faces[right[faces].all(1) & (hand[faces].max(1) > 0.0)]
    finger = np.array([int(p.split("Finger")[1][0]) if "Finger" in p else -1 for p in part], float)
    wrist, knuckle = joint("Hand"), [joint("Finger%d" % i) for i in range(1, 5)]
    along = np.mean(knuckle, 0) - wrist
    reach = np.linalg.norm(along)
    along /= reach
    across = knuckle[0] - knuckle[3]
    across -= along * (across @ along)
    across /= np.linalg.norm(across)
    back = np.cross(along, across)
    if back @ np.array([-1.0, 0.3, 0.0]) < 0:          # the arm hangs down: the back of the right hand looks out to the right
        back = -back
    vals = np.concatenate([pos, nor, hand[:, None], finger[:, None]], 1)
    img, hit = raster(uv, faces, vals, rect, n)
    img, _ = spread(img, hit)
    P, Nn, on = img[..., :3], img[..., 3:6], np.clip(img[..., 6] * 1.4 - 0.2, 0, 1)
    up = smoothstep(-0.05, 0.45, Nn @ back)
    x, y = (P - wrist) @ along / reach, (P - wrist) @ across / np.linalg.norm(knuckle[0] - knuckle[3])
    rng = np.random.default_rng(7)
    h = np.zeros((n, n))
    ridge = lambda dist, width: np.exp(-(dist / width) ** 2)
    def way(points, width, height):
        nonlocal h
        best, at = np.full((n, n), 1e9), np.zeros((n, n))
        w = np.asarray(points, float)
        q = np.stack([x * reach, y * 60.0], -1)
        w = w * [reach, 60.0]
        for i in range(len(w) - 1):
            a, b = w[i], w[i + 1]
            t = np.clip(((q - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
            r = np.linalg.norm(q - a - t[..., None] * (b - a), axis=-1)
            at = np.where(r < best, (i + t) / (len(w) - 1), at)
            best = np.minimum(best, r)
        h += height * ridge(best, width) * np.clip(np.sin(np.pi * np.clip(at, 0.02, 0.98)), 0, 1) ** 0.4 * up * (img[..., 7] < 0.5)
    ys = [((k_ - wrist) @ across) / np.linalg.norm(knuckle[0] - knuckle[3]) for k_ in knuckle]
    for yk in ys:
        way([(0.30, yk * 0.55), (0.62, yk * 0.8), (0.96, yk)], 2.1, 0.75)
    a, b, c, e = ys
    way([(0.10, a * 0.7), (0.32, (a + b) * 0.42), (0.55, (a + b) * 0.5), (0.80, (a + b) * 0.55), (1.0, (a + b) * 0.52)], 1.5, 0.60)
    way([(0.34, (a + b) * 0.42), (0.48, b * 0.8 + 0.04), (0.60, (b + c) * 0.5), (0.86, (b + c) * 0.5 + 0.03)], 1.3, 0.55)
    way([(0.05, e * 0.9), (0.30, (c + e) * 0.55), (0.46, (c + e) * 0.5), (0.70, (c + e) * 0.55), (0.98, (c + e) * 0.5)], 1.5, 0.60)
    way([(0.46, (c + e) * 0.5), (0.58, (b + c) * 0.52 - 0.03), (0.62, (b + c) * 0.5)], 1.2, 0.45)
    # Folds over the joints of each finger, and on the thumb.
    for i in range(0, 5):
        names = ["Finger%d" % i, "Finger%d1" % i, "Finger%d2" % i]
        js = [joint(j) for j in names]
        for q, (j, count, gap) in enumerate([(js[1], 5, 1.7), (js[2], 4, 1.3)] + ([(js[0], 4, 2.4)] if i else [])):
            axis = js[2] - js[1] if q else js[1] - js[0]
            axis = axis / np.linalg.norm(axis)
            s = (P - j) @ axis
            near = (np.linalg.norm(P - j - s[..., None] * axis, axis=-1) < (12 if q < 2 else 13)) * up
            if q < 2:
                near = near * (np.abs(img[..., 7] - i) < 0.5)
            wave = 0.5 * np.sin(((P - j) @ across) * 0.9 + rng.uniform(0, 6))
            for z in range(count):
                h -= 0.42 * rng.uniform(0.6, 1.1) * ridge(s + wave - (z - (count - 1) / 2) * gap, 0.42) * near
            h += 0.25 * ridge(s, count * gap * 0.6) * near
    net = 1 - np.abs(noise(n, 46, 3, (1.0, 1.2))) * 2.6
    h += 0.075 * blur(net, 0.6) * up
    h = blur(h, 0.7) * on * hit
    du, dv = np.gradient(P, axis=1), np.gradient(P, axis=0)
    mu, mv = np.clip(np.linalg.norm(du, axis=-1), 0.08, 1.5), np.clip(np.linalg.norm(dv, axis=-1), 0.08, 1.5)
    gy, gx = np.gradient(h)
    sx, sy = np.where(hit, -gx / blur(mu, 3), 0), np.where(hit, gy / blur(mv, 3), 0)
    dark = np.clip((blur(h, 7) - h) / 0.8, 0, 1) * hit
    return np.dstack([sx / SLOPE * 0.5 + 0.5, sy / SLOPE * 0.5 + 0.5, dark]), [round(float(v), 5) for v in rect]

def save(rgb, path, res, quality=88):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path, "WEBP", quality=quality, method=6)
    with open(path + ".import", "w") as f:
        f.write(IMPORT.format(name=res, mode=2))

def half(x):
    return np.dstack([x[..., i].reshape(N // 2, 2, N // 2, 2).mean((1, 3)) for i in range(3)])

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--game", required=True)
    ap.add_argument("--dump", default="")
    ap.add_argument("--out", default="")
    ap.add_argument("--id", default="")
    ap.add_argument("--sheet", default="")
    a = ap.parse_args()
    avatars = os.path.join(a.game, "characters", "avatars")
    out = a.out or os.path.join(a.game, "characters", "age")
    ids = [i for i in sorted(os.listdir(avatars)) if not a.id or i in a.id.split(",")]
    tiles = []
    index_file = os.path.join(out, "index.json")
    index = json.load(open(index_file)) if os.path.exists(index_file) else {}
    for aid in ids:
        folder = os.path.join(avatars, aid)
        hair, skin, bright = head(aid, folder)
        m = half(np.dstack([hair, skin, bright]))
        save(m, os.path.join(out, "masks", aid + ".webp"), "masks/%s.webp" % aid)
        if a.sheet:
            c = np.asarray(Image.open(os.path.join(folder, "head_col.webp")).convert("RGB").resize((N // 2, N // 2))) / 255.0
            t = c * 0.45 + 0.55 * np.dstack([m[..., 0], m[..., 1] * 0.7, m[..., 0] * 0])
            t = Image.fromarray((np.hstack([c, t])* 255).astype(np.uint8)).resize((640, 320))
            ImageDraw.Draw(t).text((4, 4), aid, fill=(255, 255, 0))
            tiles.append(t)
        if os.path.exists(os.path.join(folder, "opacity_col.webp")):
            save(strands(folder), os.path.join(out, "masks", aid + "_opacity.webp"), "masks/%s_opacity.webp" % aid)
        index.setdefault(aid, {})
        if a.dump:
            index[aid].pop("hands", None)
            old, rect = hands(aid, folder, a.dump)
            if rect:
                save(old, os.path.join(out, "hands", aid + ".webp"), "hands/%s.webp" % aid, 93)
                index[aid]["hands"] = rect
        print(aid, "hair %.2f skin %.2f" % (hair.mean(), skin.mean()), flush=True)
    with open(index_file, "w") as f:
        json.dump(index, f, indent=1, sort_keys=True)
    if a.sheet:
        rows = (len(tiles) + 2) // 3
        s = Image.new("RGB", (1920, rows * 320))
        for i, t in enumerate(tiles):
            s.paste(t, (i % 3 * 640, i // 3 * 320))
        s.save(a.sheet)
