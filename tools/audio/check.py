"""Measures every rendered sound: python check.py [--sheet=DIR] [id ...]

Reads the ogg files, not the recipes, so it sees what the game plays. Exits with 1 when a file breaks a rule.
--sheet draws spectrograms (log frequency 40 Hz to 20 kHz upwards, time to the right) to PNG."""
import json
import os
import sys

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")

import numpy as np

import dsp
import ogg
from registry import KINDS
from render import ALL, AUDIO, target

BANDS = (0, 120, 500, 2000, 6000, 22050)


def measure(id, name):
    s = ALL[id]
    raw = ogg.read(os.path.join(AUDIO, "sounds", name + ".ogg"))
    x = raw[:, ogg.LEAD:] if s.loop else raw
    most, whole = dsp.loudness(x, KINDS[s.kind][1])
    spec = (np.abs(np.fft.rfft(x)) ** 2).sum(0)
    f = np.fft.rfftfreq(x.shape[-1], 1 / dsp.SR)
    total = spec.sum()
    m = {
        "name": name, "seconds": x.shape[-1] / dsp.SR, "channels": x.shape[0],
        "peak": 20 * np.log10(np.abs(x).max()), "true_peak": 20 * np.log10(dsp.true_peak(x)),
        "loud": whole if s.loop else most, "dc": 20 * np.log10(np.abs(x.mean(-1)).max() + 1e-9),
        "bands": [100 * spec[(f >= a) & (f < b)].sum() / total for a, b in zip(BANDS, BANDS[1:])],
        "centre": float((spec * f).sum() / total),
    }
    if s.loop:
        m["seam"] = ogg.seam(x)
    else:
        m["ends"] = 20 * np.log10(max(np.abs(x[:, 0]).max(), np.abs(x[:, -1]).max()) / np.abs(x).max() + 1e-9)
    return m, x


def complaints(s, m):
    out = []
    if m["true_peak"] > -0.5:
        out.append("peak")
    if m["dc"] > m["peak"] - 42:
        out.append("dc")
    if abs(m["loud"] - target(s)) > (4.5 if not s.loop else 1.5):
        out.append("loudness is %+.1f off" % (m["loud"] - target(s)))
    if s.loop and m["seam"] > -36:
        out.append("seam")
    if not s.loop and m["ends"] > -36:
        out.append("ends")
    if s.kind in ("stem", "bed") and m["channels"] != 2:
        out.append("mono")
    return out


# --- pictures ---------------------------------------------------------------------------------------------------------------

_MAP = np.array([[0, 0, 4], [28, 16, 68], [79, 18, 123], [129, 37, 129], [181, 54, 122], [229, 80, 100], [251, 135, 97], [254, 194, 135], [252, 253, 191]], float)


def picture(x, width, height, seconds=None):
    """A spectrogram as an RGB array. Range: 78 dB under the loudest point."""
    x = np.atleast_2d(x).mean(0)
    if seconds:
        x = x[:dsp.samples(seconds)]
    size = 2048 if len(x) > dsp.SR * 0.5 else 1024
    hop = max(1, len(x) // width)
    pad = np.pad(x, (size // 2, size))
    at = np.minimum(np.arange(width) * len(x) // width, len(x) - 1)
    seg = np.lib.stride_tricks.sliding_window_view(pad, size)[at] * np.hanning(size)
    if hop > size:  # long files: average a few frames per column, or short events fall between them
        for k in range(1, 4):
            seg = np.concatenate([seg, np.lib.stride_tricks.sliding_window_view(pad, size)[np.minimum(at + k * hop // 4, len(x) - 1)] * np.hanning(size)])
    mag = (np.abs(np.fft.rfft(seg)) ** 2).reshape(-1, width, size // 2 + 1).max(0)
    edges = 40 * (20000 / 40) ** (np.arange(height + 1) / height) / dsp.SR * size
    img = np.zeros((height, width))
    for i in range(height):
        a, b = edges[i], edges[i + 1]
        img[height - 1 - i] = mag[:, int(a):int(b) + 1].max(1) if int(b) > int(a) else mag[:, int(round(a))]
    v = np.clip(1 + (10 * np.log10(img + 1e-14) - 10 * np.log10(img.max() + 1e-14)) / 78, 0, 1) * (len(_MAP) - 1)
    lo = np.minimum(v.astype(int), len(_MAP) - 2)
    return (_MAP[lo] + (_MAP[lo + 1] - _MAP[lo]) * (v - lo)[..., None]).astype(np.uint8)


def sheet(path, cells, columns=6, w=300, h=130):
    from PIL import Image, ImageDraw
    rows = (len(cells) + columns - 1) // columns
    im = Image.new("RGB", (columns * (w + 8) + 8, rows * (h + 26) + 8), (24, 26, 30))
    d = ImageDraw.Draw(im)
    for i, (label, x) in enumerate(cells):
        px, py = 8 + (i % columns) * (w + 8), 6 + (i // columns) * (h + 26)
        d.text((px, py), label, fill=(230, 220, 200))
        im.paste(Image.fromarray(picture(x, w, h)), (px, py + 14))
        for f in (100, 1000, 10000):
            y = py + 14 + h - int(h * np.log(f / 40) / np.log(500))
            d.line([(px, y), (px + 5, y)], fill=(255, 255, 255))
    im.save(path)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--"))
    cat = json.load(open(os.path.join(AUDIO, "sounds.json")))
    bad, cells = 0, []
    print("%-24s %7s %6s %7s %6s  %-24s %6s %6s" % ("file", "s", "peak", "LUFS", "dc", "% under 120 500 2k 6k 22k", "centre", "seam"))
    for id in args or cat:
        for k, name in enumerate(cat[id]["files"]):
            m, x = measure(id, name)
            wrong = complaints(ALL[id], m)
            bad += bool(wrong)
            print("%-24s %7.2f %6.1f %7.1f %6.0f  %4.0f %4.0f %4.0f %4.0f %4.0f  %6.0f %6s %s" % (name, m["seconds"], m["true_peak"], m["loud"], m["dc"], *m["bands"], m["centre"], "%.0f" % m["seam"] if "seam" in m else "", "  <-- " + ", ".join(wrong) if wrong else ""))
            if k < int(opts.get("each", 1)):
                cells.append(("%s  %.2f s" % (name, m["seconds"]), x))
    print("%d files break a rule" % bad)
    if "sheet" in opts:
        os.makedirs(opts["sheet"], exist_ok=True)
        for i in range(0, len(cells), 30):
            sheet(os.path.join(opts["sheet"], "sheet_%02d.png" % (i // 30 + 1)), cells[i:i + 30])
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
