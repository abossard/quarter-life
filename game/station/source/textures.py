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
