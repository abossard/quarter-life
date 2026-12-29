#!/usr/bin/env python3
"""Rocketbox TGA textures to small webp files that Godot imports GPU compressed.

    python3 -I textures.py --src DIR --out GAME/characters/avatars [--id medical_male_01] [--jobs 3]

For each part of an avatar (body, head, helmet, …):
  <part>_col.webp   colour; for parts with alpha the colour is grown into the clear area, so that edges do not halo
  <part>_nor.webp   normal map
  <part>_srm.webp   R specular, G roughness, B skin mask (for the scattering in skin.gdshader)
Needs pillow and numpy.
"""
import argparse, concurrent.futures as cf, glob, os, re
import numpy as np
from PIL import Image, ImageFilter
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

def cast():
    for line in open(os.path.join(HERE, "cast.txt")):
        words = line.split("#")[0].split()
        if words:
            yield words[0], words[1]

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

def skin_mask(rgb, part, tone):
    """1 where the colour is that of this person's skin. tone: colour of the cheeks."""
    if tone is None or part not in ("head", "body"):
        return np.zeros(rgb.shape[:2], np.float32)
    d = np.linalg.norm(chroma(rgb) - chroma(tone), axis=-1)
    lum, ref = rgb.mean(-1), tone.mean()
    m = np.clip(1.0 - (d - 0.035) / 0.045, 0, 1) * np.clip((lum / ref - 0.35) / 0.25, 0, 1)
    return np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(1.5))).astype(np.float32) / 255

def one(row, src, out):
    kind, name = row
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
    size = 0
    for part, maps in parts.items():
        if part == "pistol" or "color" not in maps:
            continue
        px = SIZE.get(part, OTHER)
        col = Image.open(maps["color"])
        px = min(px, col.size[0])
        alpha = col.mode == "RGBA" and np.asarray(col)[..., 3].min() < 250
        path = lambda s: os.path.join(dst, "%s_%s.webp" % (part, s))
        if alpha:
            save(grow(col).resize((px, px), Image.LANCZOS), path("col"), 88)
        else:
            col = col.convert("RGB").resize((px, px), Image.LANCZOS)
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
