#!/usr/bin/env python3
"""Rocketbox TGA textures to small webp files that Godot imports GPU compressed.

    python3 -I textures.py --src DIR --out GAME/characters/avatars [--id medical_male_01] [--jobs 3]

For each part of an avatar (body, head, helmet, …):
  <part>_col.webp   colour; for parts with alpha the colour is grown into the clear area, so that edges do not halo
  <part>_nor.webp   normal map
  <part>_srm.webp   R specular, G roughness, B skin mask (for person.gdshader)
The library uses some faces twice. skin=, hair= and eyes= in cast.txt give such a person a complexion of their own.
Needs pillow and numpy.
"""
import argparse, concurrent.futures as cf, glob, os, re
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__))

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://{res}"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=true
detect_3d/compress_to=0
"""
SIZE = {"body": 1024, "head": 1024, "opacity": 1024}   # everything else is small on screen
OTHER = 512

EYE = (0.207, 0.875, 0.055)     # where the library keeps the eyeball in every head texture: middle and radius
# Fair hair has the colour of skin, so where it lies has to be drawn: the left half of the head texture.
HAIR = {"construction_female_01": [(0, 0), (0.47, 0), (0.47, 0.06), (0.39, 0.13), (0.350, 0.22), (0.338, 0.34), (0.295, 0.325), (0.262, 0.318),
    (0.240, 0.36), (0.222, 0.42), (0.10, 0.455), (0, 0.46)]}
LUMA = np.array([0.30, 0.59, 0.11], np.float32)

def cast():
    for line in open(os.path.join(HERE, "cast.txt")):
        words = line.split("//")[0].split()
        if words:
            yield words[0], words[1], dict(w.split("=") for w in words[2:])

def save(im, path, quality, normal=False):
    im.save(path, "WEBP", quality=quality, method=6)
    res = path.replace(os.sep, "/").split("/game/", 1)[-1]
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w") as f:
            f.write(IMPORT.format(res=res, normal=1 if normal else 2))

def box(x, r):
    """Box blur of a float image, edges repeated."""
    for axis in (0, 1):
        pad = [(r + 1, r) if i == axis else (0, 0) for i in range(3)]
        c = np.cumsum(np.pad(x, pad, mode="edge").astype(np.float64), axis)
        n = x.shape[axis]
        x = (np.take(c, range(2 * r + 1, 2 * r + 1 + n), axis) - np.take(c, range(0, n), axis)) / (2 * r + 1)
    return x

def grow(im):
    """Fills clear pixels with the colour of the nearest solid ones."""
    a = np.asarray(im).astype(np.float32)
    rgb, w = a[..., :3], a[..., 3:] / 255.0
    acc, sum_w = rgb * w, w.copy()
    out, have = np.where(sum_w > 0.5, rgb, 0), (sum_w > 0.5).astype(np.float32)
    for r in (2, 4, 8, 16, 32, 64):
        b, bw = box(acc, r), box(sum_w, r)
        fill = np.where(bw > 1e-3, b / np.maximum(bw, 1e-3), 0)
        new = (bw > 1e-3) & (have < 0.5)
        out, have = np.where(new, fill, out), np.where(new, 1.0, have)
    mean = (acc.sum((0, 1)) / max(sum_w.sum(), 1.0))
    out = np.where(have > 0.5, out, mean)
    return Image.fromarray(np.dstack([np.clip(out, 0, 255), a[..., 3]]).astype(np.uint8), "RGBA")

def chroma(rgb):
    s = rgb.sum(-1, keepdims=True) + 24.0
    return rgb / s

def linear(rgb):
    return (np.asarray(rgb, np.float32) / 255) ** 2.2

def smooth(x, lo, hi):
    x = np.clip((x - lo) / (hi - lo), 0, 1)
    return x * x * (3 - 2 * x)

def blur(m, r):
    return np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))).astype(np.float32) / 255

def in_outline(half, n):
    m = Image.new("L", (n, n))
    for side in (half, [(1 - x, y) for x, y in half]):
        ImageDraw.Draw(m).polygon([(x * n, y * n) for x, y in side], fill=255)
    return np.asarray(m).astype(np.float32) / 255

def complexion(im, part, tone, want, outline=None):
    """Skin darkens like a filter in front of it, so pores, lips and shadows keep their relief. Hair keeps its strands.
    want: {"skin": colour of the cheeks, "hair": mean colour, "eyes": colour of the iris}, all optional, as #rrggbb."""
    want = {k: np.array([int(v[i:i + 2], 16) for i in (1, 3, 5)], np.float32) for k, v in want.items() if k in ("skin", "hair", "eyes")}
    if tone is None or not want or part not in ("head", "body", "opacity"):
        return im
    a = np.asarray(im).astype(np.float32)
    rgb, lin = a[..., :3], linear(a[..., :3])
    lum = lin @ LUMA
    n = a.shape[0]
    y, x = np.mgrid[0:n, 0:n] / float(n)
    off_skin = np.linalg.norm(chroma(rgb) - chroma(tone), axis=-1)
    if part == "body":                                      # hands and legs are a little pinker than the cheeks
        near = (off_skin < 0.10) & (np.abs(rgb.mean(-1) / tone.mean() - 1) < 0.35)
        if near.mean() > 0.002:
            tone = np.median(rgb[near], 0)
            off_skin = np.linalg.norm(chroma(rgb) - chroma(tone), axis=-1)
    skin = np.zeros((n, n), np.float32)
    if part != "opacity":
        skin = (1 - smooth(off_skin, 0.045, 0.10)) * smooth(rgb.mean(-1) / tone.mean(), 0.22, 0.42)
    if part == "head":
        face = (y < 0.84) & ~((x < 0.13) & (y > 0.615))     # eyeball, mouth and hair cards lie outside
        middle = ((x - 0.5) / 0.17) ** 2 + ((y - 0.40) / 0.16) ** 2 < 1
        skin = np.where(middle, np.maximum(skin, 0.92), skin) * face
    if part != "opacity":                                   # lips, ears and knuckles, but no white cloth
        r, g, b = (rgb[..., i] + 8 for i in range(3))
        red = (off_skin < 0.16) & (r > 1.22 * b) & (r > 1.24 * g) & (rgb.mean(-1) > tone.mean() * 0.45)
        skin = np.maximum(skin, 0.92 * (red & (face if part == "head" else True)))
    if part == "head" and outline:
        skin *= 1 - in_outline(outline, n)
    skin = blur(skin, n / 700)[..., None]
    out = lin
    if "hair" in want and part in ("head", "opacity"):
        is_hair = (1 - skin[..., 0]) * ((y < 0.62) | (x > 0.62) if part == "head" else 1.0)
        solid = is_hair > 0.6
        if part == "opacity":
            solid &= a[..., 3] > 128
        strand = lum / max(np.median(lum[solid]), 0.004)
        dyed = linear(want["hair"]) * np.clip(strand, 0, 3.2)[..., None]
        out = out + (dyed - out) * is_hair[..., None]
    if "skin" in want:
        pigment = linear(want["skin"]) / linear(tone)
        out = out * (1 - skin + skin * pigment)
    if "eyes" in want and part == "head":
        r = np.hypot(x - EYE[0], y - EYE[1]) / EYE[2]
        iris = (1 - smooth(r, 0.40, 0.50)) * smooth(lum, 0.004, 0.02)
        tinted = linear(want["eyes"]) * np.clip(lum / 0.10, 0.3, 2.2)[..., None]
        out = out + (tinted - out) * iris[..., None]
    a[..., :3] = np.clip(out, 0, 1) ** (1 / 2.2) * 255
    return Image.fromarray(a.astype(np.uint8), im.mode)

def skin_mask(rgb, part, tone):
    """1 where the colour is that of this person's skin. tone: colour of the cheeks."""
    if tone is None or part not in ("head", "body"):
        return np.zeros(rgb.shape[:2], np.float32)
    d = np.linalg.norm(chroma(rgb) - chroma(tone), axis=-1)
    lum, ref = rgb.mean(-1), tone.mean()
    m = np.clip(1.0 - (d - 0.040) / 0.018, 0, 1) * np.clip((lum / ref - 0.42) / 0.22, 0, 1)
    return np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(1.5))).astype(np.float32) / 255

def one(row, src, out):
    kind, name, want = row
    aid = name.lower()
    folder = os.path.join(src, "Assets", "Avatars", kind, name, "Textures")
    dst = os.path.join(out, aid)
    os.makedirs(dst, exist_ok=True)
    parts = {}
    for f in sorted(glob.glob(os.path.join(folder, "*.tga"))):
        m = re.match(r"[mf]\d+_([a-z]+)_(opacity_color|color|normal|specular)(_[a-z]+)?$", os.path.basename(f)[:-4])
        if m:
            parts.setdefault(m[1], {})["color" if "color" in m[2] else m[2]] = f
    tone = None
    if "head" in parts:
        h = np.asarray(Image.open(parts["head"]["color"]).convert("RGB").resize((512, 512), Image.LANCZOS)).astype(np.float32)
        tone = np.median(np.concatenate([h[185:215, 215:235].reshape(-1, 3), h[185:215, 290:310].reshape(-1, 3)]), 0)
    was = tone
    if tone is not None and "skin" in want:
        tone = np.array([int(want["skin"][i:i + 2], 16) for i in (1, 3, 5)], np.float32)
    for part, maps in parts.items():
        if part == "pistol" or "color" not in maps:
            continue
        px = SIZE.get(part, OTHER)
        col = Image.open(maps["color"])
        px = min(px, col.size[0])
        alpha = col.mode == "RGBA" and np.asarray(col)[..., 3].min() < 250
        path = lambda s: os.path.join(dst, "%s_%s.webp" % (part, s))
        if alpha:
            save(complexion(grow(col).resize((px, px), Image.LANCZOS), part, was, want, HAIR.get(aid)), path("col"), 88)
        else:
            col = complexion(col.convert("RGB").resize((px, px), Image.LANCZOS), part, was, want, HAIR.get(aid))
            save(col, path("col"), 88)
        if "normal" in maps:
            save(Image.open(maps["normal"]).convert("RGB").resize((px, px), Image.LANCZOS), path("nor"), 90, True)
        if not alpha or "specular" in maps:
            small = px // 2
            rgb = np.asarray(col.convert("RGB").resize((small, small), Image.LANCZOS)).astype(np.float32)
            spec = np.zeros((small, small), np.float32)
            if "specular" in maps:
                spec = np.asarray(Image.open(maps["specular"]).convert("L").resize((small, small), Image.LANCZOS)).astype(np.float32) / 255
            skin = skin_mask(rgb, part, tone)
            gloss = np.sqrt(np.clip(spec * 2.2, 0, 1))
            cloth_rough = np.clip(0.94 - 0.5 * gloss, 0.25, 0.95)
            skin_rough = np.clip(0.68 - 0.32 * gloss, 0.36, 0.7)
            rough = cloth_rough + (skin_rough - cloth_rough) * skin
            srm = np.dstack([np.clip(gloss, 0, 1), rough, skin])
            save(Image.fromarray((srm * 255).astype(np.uint8)), path("srm"), 85)
    size = sum(os.path.getsize(f) for f in glob.glob(os.path.join(dst, "*.webp")))
    return "%-24s %4d KB  %s" % (aid, size // 1024, " ".join(sorted(parts)))

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--id", default="")
    ap.add_argument("--jobs", type=int, default=2)
    a = ap.parse_args()
    todo = [r for r in cast() if not a.id or r[1].lower() in a.id.split(",")]
    with cf.ProcessPoolExecutor(a.jobs) as ex:
        for line in ex.map(one, todo, [os.path.abspath(a.src)] * len(todo), [os.path.abspath(a.out)] * len(todo)):
            print(line, flush=True)
