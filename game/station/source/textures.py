"""Makes the textures of the station module. Everything is drawn here, from nothing: no source images.
Run: python textures.py ../textures"""
import sys, numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
out = sys.argv[1]
rng = np.random.default_rng(14)

def field(n, slope, low=1):
    """Noise that tiles: random phases under a power law."""
    f = np.fft.fftfreq(n) * n
    k = np.hypot(*np.meshgrid(f, f))
    amp = np.where(k < low, 0, 1 / np.maximum(k, 1) ** slope)
    x = np.fft.ifft2(np.exp(2j * np.pi * rng.random((n, n))) * amp).real
    lo, hi = np.percentile(x, [0.5, 99.5])
    return np.clip((x - lo) / (hi - lo), 0, 1)

n = 512
blotch, grain = field(n, 1.7, 2), field(n, 0.7, 12)
scratch = Image.new("L", (n * 3, n * 3), 0)
d = ImageDraw.Draw(scratch)
for _ in range(190):
    x, y = rng.integers(0, n, 2); a = rng.normal(0.4, 0.5); l = rng.integers(8, 90); v = int(rng.integers(90, 255))
    for ox in range(3):
        for oy in range(3):
            d.line([x + ox * n, y + oy * n, x + ox * n + l * np.cos(a), y + oy * n + l * np.sin(a)], fill=v, width=1)
scratch = np.asarray(scratch.filter(ImageFilter.GaussianBlur(0.5)).crop((n, n, 2 * n, 2 * n))) / 255.0
rgb = np.stack([blotch, grain, np.clip(scratch * 1.6, 0, 1)], -1)
Image.fromarray((rgb * 255).astype("uint8")).save(f"{out}/noise.png")

# A soft puff for smoke and dust.
m = 256
yy, xx = np.mgrid[0:m, 0:m] / (m - 1) * 2 - 1
r = np.hypot(xx, yy)
puff = np.clip(1 - r, 0, 1) ** 1.2 * (0.45 + 0.9 * field(m, 1.6, 2))
puff = np.clip(puff * 1.15, 0, 1)
Image.fromarray(np.dstack([np.full((m, m, 3), 255, "uint8"), (puff * 255).astype("uint8")]), "RGBA").save(f"{out}/puff.png")

# Paper: a listing on green-bar stock, and a typed memo.
def mono(size):
    return ImageFont.truetype("../../assets/fonts/VT323.ttf", size)
code = ["func (g *Gate) Raise(ctx context.Context) error {", "  g.mu.Lock()", "  defer g.mu.Unlock()", "  if g.state == Raised {", "    return nil", "  }",
        "  for i := 0; i < g.links; i++ {", "    if err := g.pull(ctx); err != nil {", "      return fmt.Errorf(\"link %d: %w\", i, err)", "    }", "  }",
        "  g.state = Raised", "  return nil", "}", "", "// The moat is out of scope.", "", "func (g *Gate) Lower() {", "  g.state = Lowered", "}", ""]
im = Image.new("RGB", (512, 512), (238, 236, 224)); d = ImageDraw.Draw(im)
for i in range(0, 512, 64):
    d.rectangle([22, i, 490, i + 31], fill=(205, 226, 204))
for i in range(32):
    d.text((44, i * 16 - 1), f"{(i * 7 + 110):04d}  {code[i % len(code)]}", fill=(58, 60, 66), font=mono(17))
    for x in (11, 501):
        d.ellipse([x - 4, i * 16 + 4, x + 4, i * 16 + 12], fill=(120, 118, 110))
im.save(f"{out}/listing.png")
im = Image.new("RGB", (512, 724), (236, 230, 214)); d = ImageDraw.Draw(im)
d.ellipse([44, 40, 92, 88], outline=(214, 112, 30), width=5)
d.text((56, 44), "\u00bc", fill=(214, 112, 30), font=mono(42))
d.text((110, 46), "THE MULTIPLEX", fill=(50, 48, 46), font=mono(44))
d.line([44, 104, 468, 104], fill=(50, 48, 46), width=2)
memo = ["MEMO 114-B", "", "To:   all bays", "From: the daemon", "Re:   the telephones", "", "Please answer on the second ring.", "The first ring is for the ghosts.", "",
        "Do not feed the daemon after", "midnight. Last time it forked.", "", "Mugs left in the relay room", "will be garbage collected.", "", "The drawbridge test is flaky.", "Do not stand on the drawbridge."]
for i, t in enumerate(memo):
    d.text((48, 124 + i * 31), t, fill=(62, 60, 64), font=mono(31))
im.save(f"{out}/memo.png")

# The mark: one quarter, white on black. The ring is drawn by the shader. Rajdhani has no such glyph, so it is set by hand.
f = ImageFont.truetype("../../assets/fonts/Rajdhani-Bold.ttf", 290)
im = Image.new("L", (512, 512), 0); d = ImageDraw.Draw(im)
def digit(t, cx, cy):
    b = d.textbbox((0, 0), t, font=f)
    d.text((cx - (b[0] + b[2]) / 2, cy - (b[1] + b[3]) / 2), t, fill=255, font=f)
digit("1", 140, 166); digit("4", 366, 346)
d.polygon([(330, 70), (374, 70), (182, 442), (138, 442)], fill=255)
im.resize((256, 256), Image.LANCZOS).save(f"{out}/mark.png")

# ---- what lies on a desk when TUIOS has something to say ----
def bold(size):
    return ImageFont.truetype("../../assets/fonts/Rajdhani-Bold.ttf", size)

# A work order: the sheet that stands for a queued prompt.
im = Image.new("RGB", (512, 688), (240, 232, 208)); d = ImageDraw.Draw(im)
d.rectangle([0, 0, 512, 96], fill=(214, 104, 28))
d.text((28, 10), "WORK ORDER", fill=(250, 240, 220), font=bold(72))
d.ellipse([430, 18, 490, 78], outline=(250, 240, 220), width=6)
d.text((445, 20), "\u00bc", fill=(250, 240, 220), font=mono(54))
for i, t in enumerate(["No.", "For", "From"]):
    d.text((28, 112 + i * 44), t, fill=(120, 96, 70), font=bold(34))
    d.line([112, 146 + i * 44, 484, 146 + i * 44], fill=(150, 126, 96), width=2)
for i in range(9):
    y = 276 + i * 36
    d.line([28, y + 26, 484, y + 26], fill=(208, 194, 162), width=2)
    x = 30
    while i < 7 and x < (440 if i < 6 else 220):                       # somebody's handwriting, seen from too far
        w = int(rng.integers(18, 62))
        pts = [(x + k * w / 9, y + 14 + float(rng.normal(0, 5))) for k in range(10)]
        d.line(pts, fill=(38, 48, 92), width=4, joint="curve"); x += w + 14
d.rectangle([28, 620, 484, 664], outline=(120, 96, 70), width=3)
d.text((40, 622), "IN ORDER OF ARRIVAL. NO PUSHING.", fill=(120, 96, 70), font=bold(30))
im.save(f"{out}/order.png")

# The back of an envelope, with a seal.
w, h = 512, 352
im = Image.new("RGB", (w, h), (226, 212, 178)); d = ImageDraw.Draw(im)
g = np.asarray(im).astype(float) * (0.96 + 0.08 * field(512, 0.9, 6)[:h, :w, None])
im = Image.fromarray(np.clip(g, 0, 255).astype("uint8")); d = ImageDraw.Draw(im)
edge, dark = (150, 130, 96), (196, 180, 144)
d.polygon([(0, h), (w * 0.47, h * 0.45), (w * 0.53, h * 0.45), (w, h)], fill=(218, 203, 168), outline=edge)
shade = Image.new("L", (w, h), 0); ImageDraw.Draw(shade).polygon([(0, 8), (w / 2, h * 0.64), (w, 8), (w, 0), (0, 0)], fill=150)
im = Image.composite(Image.new("RGB", (w, h), dark), im, shade.filter(ImageFilter.GaussianBlur(7))); d = ImageDraw.Draw(im)
d.polygon([(0, 0), (w * 0.46, h * 0.56), (w * 0.5, h * 0.6), (w * 0.54, h * 0.56), (w, 0)], fill=(232, 219, 187), outline=edge)
d.rectangle([0, 0, w - 1, h - 1], outline=edge, width=3)
cx, cy = w / 2, h * 0.56
blob = [(cx + (56 + 5 * np.sin(a * 5 + 1) + 4 * np.sin(a * 3)) * np.cos(a), cy + (54 + 5 * np.sin(a * 4)) * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 60)]
d.polygon([(x + 3, y + 5) for x, y in blob], fill=(120, 84, 60)); d.polygon(blob, fill=(196, 74, 20))
d.ellipse([cx - 40, cy - 40, cx + 40, cy + 40], fill=(214, 92, 30), outline=(150, 50, 10), width=4)
d.text((cx - 21, cy - 34), "\u00bc", fill=(118, 36, 6), font=mono(66))
im.save(f"{out}/envelope.png")

# The sign on the rope: a raised hand, two words, and room below for who asked and why.
w, h = 784, 328
im = Image.new("RGB", (w * 2, h * 2), (238, 230, 210)); d = ImageDraw.Draw(im)
S = 2
def rr(box, r, **k): d.rounded_rectangle([v * S for v in box], r * S, **k)
rr((8, 8, w - 8, h - 8), 20, outline=(168, 30, 22), width=9 * S)
cx, cy, R = 158, 164, 122
d.ellipse([(cx - R) * S, (cy - R) * S, (cx + R) * S, (cy + R) * S], fill=(178, 32, 24))
white = (246, 240, 226)
for x, top, tall in ((-46, -58, 90), (-16, -78, 90), (14, -72, 90), (43, -50, 80)):                     # fingers, palm, thumb
    rr((cx + x - 12, cy + top, cx + x + 12, cy + top + tall), 12, fill=white)
rr((cx - 58, cy - 10, cx + 55, cy + 78), 30, fill=white)
d.line([((cx + 26) * S, (cy + 52) * S), ((cx + 78) * S, (cy + 4) * S)], fill=white, width=25 * S)
d.polygon([((cx + a) * S, (cy + b) * S) for a, b in ((40, 6), (55, 14), (68, 14), (40, 60))], fill=white)
d.ellipse([(cx + 66) * S, (cy - 8) * S, (cx + 90) * S, (cy + 16) * S], fill=white)
d.text((304 * S, 8 * S), "HANDS OFF", fill=(168, 30, 22), font=ImageFont.truetype("../../assets/fonts/Rajdhani-Bold.ttf", 98 * S))
d.line([306 * S, 130 * S, 748 * S, 130 * S], fill=(168, 30, 22), width=5 * S)
im.resize((w, h), Image.LANCZOS).save(f"{out}/hands_off.png")

# Cork: grains of many browns, a few of them nearly black. Tiles.
n = 512
grain_size = 6200
px, py = rng.random(grain_size) * n, rng.random(grain_size) * n
tone = np.clip(rng.normal(0.62, 0.13, grain_size), 0.2, 1.0); tone[rng.random(grain_size) < 0.05] = 0.22
big = Image.new("RGB", (n * 3, n * 3), (138, 92, 52)); d = ImageDraw.Draw(big)
for i in range(grain_size):
    r = 2.2 + rng.random() * 5.2; k = 5 + int(rng.integers(0, 3)); a0 = rng.random() * 6
    shape = [(r * (0.7 + 0.5 * rng.random()) * np.cos(a0 + 6.283 * j / k), r * (0.7 + 0.5 * rng.random()) * np.sin(a0 + 6.283 * j / k)) for j in range(k)]
    c = tuple(int(v * tone[i]) for v in (244, 176, 108))
    for ox in range(3):
        for oy in range(3):
            d.polygon([(px[i] + ox * n + x, py[i] + oy * n + y) for x, y in shape], fill=c)
big.crop((n, n, 2 * n, 2 * n)).filter(ImageFilter.GaussianBlur(0.6)).save(f"{out}/cork.png")
