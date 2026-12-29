"""Things that people wear and sit in, made in Blender. Own work of this project.

    python models.py GAME [wheelchair wear]

Writes game/characters/wheelchair/wheelchair.glb and game/characters/wear/kit.glb. The mesh helpers and the names of the
materials are those of the station module (game/station/source/kit.py, station_kit.gd); "accent" and "strap" are filled
in by the game. Axes: metres, Y up. The wheelchair faces -Z like a Character; what is worn on the head faces +Z like the
skeleton of the avatars.
"""
import math, os, sys
import bpy
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "station", "source"))
import kit
from kit import Model, arc_points, circle, rot, rounded

WHEEL, RIM, AXLE = 0.305, 0.262, (0.268, 0.303, 0.0)      # radius of the tyre and of the push rim, hub of the left wheel

def bend(points, r=0.05, n=6):
    """A polyline with its corners rounded, for bent tubes."""
    out = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        ab, cb = [a[i] - b[i] for i in range(3)], [c[i] - b[i] for i in range(3)]
        la, lc = math.dist(a, b), math.dist(c, b)
        k = min(r, la * 0.45, lc * 0.45)
        p, q = [b[i] + ab[i] / la * k for i in range(3)], [b[i] + cb[i] / lc * k for i in range(3)]
        for j in range(n + 1):
            t = j / n
            out.append(tuple((1 - t) ** 2 * p[i] + 2 * t * (1 - t) * b[i] + t * t * q[i] for i in range(3)))
    out.append(points[-1])
    return out

def pad(m, w, d, h, material, at, turn=None, belly=0.0):
    """An upholstered block, lying: a rounded slab with soft edges."""
    rings = []
    for t, s in ((0.0, 0.93), (0.12, 0.985), (0.45, 1.0), (0.72, 0.985), (0.90, 0.93), (0.98, 0.82), (1.0 + belly, 0.5)):
        rings.append((t * h, w - (1 - s) * 0.30, d - (1 - s) * 0.30, 0.055 * s, 0, 0))
    m.loft(rings, material, 7, 60, at=at, turn=(turn or rot()) @ rot(-90))

def wheelchair(m):
    """An active chair with a rigid frame. Origin: floor under the hips. The seat cushion is at 0.485."""
    for s in (-1, 1):
        # One bent tube a side: back rail, down the front, to the footplate.
        m.tube(bend([(s * 0.195, 0.415, 0.165), (s * 0.195, 0.435, -0.30), (s * 0.150, 0.105, -0.425), (s * 0.120, 0.088, -0.52)], 0.07, 8), 0.0125, "accent", 12)
        # Lower rail: from the axle to the castor.
        m.tube(bend([(s * 0.196, 0.418, 0.10), (s * 0.198, 0.303, 0.0), (s * 0.200, 0.205, -0.255), (s * 0.196, 0.265, -0.355)], 0.05, 6), 0.0105, "accent", 10)
        m.tube([(s * 0.196, 0.424, -0.04), (s * 0.198, 0.300, -0.02)], 0.009, "accent", 10)
        # Back post, with a folding handle.
        m.tube(bend([(s * 0.195, 0.405, 0.145), (s * 0.195, 0.52, 0.160), (s * 0.195, 0.775, 0.205), (s * 0.195, 0.800, 0.275)], 0.035, 6), 0.0105, "accent", 10)
        m.cyl(0.0145, 0.085, (s * 0.195, 0.806, 0.306), "rubber", 'z', 14, 0.004, turn=rot(-14))
        m.box((0.030, 0.050, 0.036), (s * 0.195, 0.425, 0.150), "steel", 0.004)
        # Castor barrel and its arm.
        m.cyl(0.017, 0.062, (s * 0.222, 0.182, -0.290), "steel", 'y', 16, 0.003)
        m.cyl(0.0185, 0.006, (s * 0.222, 0.216, -0.290), "accent", 'y', 16, 0.002)
        m.tube([(s * 0.200, 0.203, -0.262), (s * 0.222, 0.190, -0.285)], 0.012, "accent", 10)
        # Axle plate, hub stub and side guard.
        m.box((0.012, 0.075, 0.060), (s * 0.207, 0.315, 0.0), "steel", 0.004)
        m.cyl(0.013, 0.05, (s * 0.232, AXLE[1], 0), "steel", 'x', 14, 0.002)
        m.extrude([(0.155, 0.43), (0.165, 0.50), (0.130, 0.590), (0.03, 0.622), (-0.10, 0.600), (-0.185, 0.530), (-0.205, 0.44)], 0.005, "plastic_dark", 'x', 0.002, 1, at=(s * 0.217, 0, 0), turn=None)
        for z, y in ((0.10, 0.455), (-0.14, 0.462)):
            m.screw((s * 0.220, y, z), 0.006, "steel", 'x', s)
        # Brake.
        m.box((0.016, 0.026, 0.050), (s * 0.206, 0.440, -0.225), "plastic_dark", 0.003)
        m.tube([(s * 0.212, 0.445, -0.225), (s * 0.226, 0.500, -0.262)], 0.0045, "steel", 8)
        m.cyl(0.0075, 0.034, (s * 0.229, 0.515, -0.272), "rubber", 'y', 12, 0.003, turn=rot(-34))
    m.tube([(-0.235, AXLE[1], 0), (0.235, AXLE[1], 0)], 0.016, "steel", 14)
    m.tube([(-0.195, 0.424, -0.02), (0.195, 0.424, -0.02)], 0.009, "steel", 10)
    m.tube([(-0.195, 0.520, 0.172), (0.195, 0.520, 0.172)], 0.008, "steel", 10)
    # Footplate with a lip, and a strap behind the calves.
    m.box((0.285, 0.008, 0.150), (0, 0.098, -0.480), "plastic_dark", 0.003, turn=rot(4))
    for i in range(5):
        m.box((0.25, 0.003, 0.006), (0, 0.1035 + 0.0016 * (i - 2) * -1, -0.480 + 0.024 * (i - 2)), "rubber", 0.001, 1, turn=rot(4))
    m.tube([(-0.118, 0.088, -0.525), (0.118, 0.088, -0.525)], 0.0105, "accent", 10)
    m.box((0.31, 0.055, 0.004), (0, 0.245, -0.352), "cloth", 0.001, 1, turn=rot(20))
    # Seat sling and cushion.
    m.box((0.385, 0.006, 0.44), (0, 0.434, -0.075), "cloth", 0.002, 1, turn=rot(-2.5))
    pad(m, 0.395, 0.445, 0.050, "cloth", (0, 0.438, -0.075), rot(-2.0))
    m.tube([(-0.195, 0.449, -0.297), (0.195, 0.449, -0.297)], 0.0022, "strap", 6)
    # Backrest: a shaped shell and a pad.
    back = rot(10)
    rings = []
    for y, w, h in ((-0.150, 0.33, 0.02), (-0.135, 0.365, 0.026), (0.0, 0.385, 0.030), (0.115, 0.360, 0.028), (0.140, 0.310, 0.022)):
        rings.append((y, w, h, 0.0105, 0, 0))
    m.loft(rings, "plastic_dark", 4, 50, at=(0, 0.655, 0.190), turn=back @ rot(-90))
    rings = [(y, w, h, 0.012, 0, 0.012) for y, w, h in ((-0.140, 0.29, 0.024), (-0.128, 0.335, 0.036), (0.0, 0.358, 0.042), (0.108, 0.335, 0.038), (0.130, 0.29, 0.024))]
    m.loft(rings, "cloth", 4, 60, at=(0, 0.655, 0.172), turn=back @ rot(-90))
    # A little bag behind it.
    pad(m, 0.24, 0.17, 0.060, "strap", (0, 0.655, 0.212), rot(100))
    m.box((0.20, 0.050, 0.006), (0, 0.690, 0.283), "strap", 0.002, 1, turn=rot(10))
    m.box((0.020, 0.024, 0.006), (0, 0.666, 0.282), "steel", 0.002, 1, turn=rot(10))
    # Cup holder on the front tube, where the right hand finds it.
    cup = (0.232, 0.470, -0.315)
    m.torus(0.044, 0.0035, (cup[0] + 0.012, cup[1] + 0.012, cup[2]), "steel", 'y', 28, 8)
    m.torus(0.040, 0.003, (cup[0] + 0.012, cup[1] - 0.050, cup[2]), "steel", 'y', 24, 8)
    for a in (20, 110, 200, 290):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        m.tube([(cup[0] + 0.012 + 0.044 * c, cup[1] + 0.012, cup[2] + 0.044 * s), (cup[0] + 0.012 + 0.040 * c, cup[1] - 0.050, cup[2] + 0.040 * s)], 0.003, "steel", 6)
    m.cyl(0.040, 0.004, (cup[0] + 0.012, cup[1] - 0.052, cup[2]), "steel", 'y', 24, 0.001)
    m.box((0.034, 0.018, 0.020), (0.200, 0.440, -0.285), "plastic_dark", 0.003)
    m.tube([(0.200, 0.440, -0.29), (0.214, 0.462, -0.30)], 0.005, "steel", 8)

    # The left wheel, about the X axis; its outer side is +X.
    m.node("Wheel", (0, 0, 0))
    tyre = [(0.2790, -0.0105), (0.2890, -0.0145), (0.2985, -0.0125), (0.3040, -0.006), (0.3050, 0.0), (0.3040, 0.006), (0.2985, 0.0125), (0.2890, 0.0145), (0.2790, 0.0105), (0.2790, -0.0105)]
    m.lathe(tyre, (0, 0, 0), "rubber", 'x', 72, 50)
    rim = [(0.2660, -0.0085), (0.2830, -0.0110), (0.2830, -0.0085), (0.2720, -0.0060), (0.2720, 0.0060), (0.2830, 0.0085), (0.2830, 0.0110), (0.2660, 0.0085), (0.2620, 0.0), (0.2660, -0.0085)]
    m.lathe(rim, (0, 0, 0), "chrome", 'x', 72, 40)
    m.lathe([(0, -0.028), (0.018, -0.028), (0.026, -0.022), (0.026, -0.018), (0.015, -0.014), (0.015, 0.014), (0.026, 0.018), (0.026, 0.022), (0.017, 0.028), (0.013, 0.034), (0, 0.035)], (0, 0, 0), "steel", 'x', 28, 40)
    m.lathe([(0, 0.0365), (0.0095, 0.0365), (0.0105, 0.034)], (0, 0, 0), "accent", 'x', 18, 40)
    for i in range(24):
        side = 1 if i % 2 else -1
        a = 2 * math.pi * i / 24
        b = a + (0.42 if i % 4 < 2 else -0.42)
        m.tube([(side * 0.020, 0.0235 * math.sin(b), 0.0235 * math.cos(b)), (side * 0.0015, 0.2635 * math.sin(a), 0.2635 * math.cos(a))], 0.0015, "chrome", 5)
    m.torus(RIM, 0.0098, (0.037, 0, 0), "chrome", 'x', 72, 12)
    for i in range(6):
        a = 2 * math.pi * (i + 0.5) / 6
        c, s = math.cos(a), math.sin(a)
        m.tube([(0.006, 0.268 * s, 0.268 * c), (0.030, 0.266 * s, 0.266 * c), (0.037, (RIM + 0.001) * s, (RIM + 0.001) * c)], 0.0042, "steel", 7)
    m.tube([(0.0, 0.262, 0.0), (0.0, 0.222, 0.0)], 0.0035, "rubber", 7)           # the valve, so that one sees it turn

    # Fork about the vertical stem, trailing towards +Z.
    m.node("Castor", (0, 0, 0))
    m.cyl(0.0075, 0.05, (0, 0.135, 0), "steel", 'y', 12, 0.001)
    m.box((0.046, 0.012, 0.036), (0, 0.128, 0.004), "steel", 0.004)
    for s in (-1, 1):
        m.extrude([(-0.012, 0.130), (0.020, 0.130), (0.050, 0.066), (0.046, 0.050), (0.030, 0.052)], 0.005, "steel", 'x', 0.0015, 1, at=(s * 0.0205, 0, 0))
        m.screw((s * 0.023, 0.060, 0.038), 0.006, "chrome", 'x', s)
    m.node("Roller", (0, 0.060, 0.038))
    m.lathe([(0.040, -0.010), (0.052, -0.0125), (0.0585, -0.009), (0.060, 0), (0.0585, 0.009), (0.052, 0.0125), (0.040, 0.010), (0.040, -0.010)], (0, 0.060, 0.038), "rubber", 'x', 32, 50)
    m.lathe([(0, -0.012), (0.012, -0.012), (0.014, -0.006), (0.036, -0.004), (0.041, -0.009), (0.041, 0.009), (0.036, 0.004), (0.014, 0.006), (0.012, 0.012), (0, 0.012)], (0, 0.060, 0.038), "plastic_grey", 'x', 28, 40)
    for i in range(3):
        a = 2 * math.pi * i / 3
        m.cyl(0.007, 0.0092, (0, 0.060 + 0.025 * math.sin(a), 0.038 + 0.025 * math.cos(a)), "plastic_dark", 'x', 10, 0.001)

def wear(m):
    """Hard parts of what is worn; the straps are fitted in the game. Each node has its own origin."""
    # Welding goggles, pushed up on the brow. Origin: the middle of their back.
    m.node("Goggles")
    for s in (-1, 1):
        t = rot(0, s * 15)
        at = (s * 0.0365, 0, 0.006)
        m.lathe([(0.0335, -0.012), (0.0345, 0.0), (0.0315, 0.012), (0.0305, 0.026), (0.0265, 0.026), (0.0265, -0.010), (0.0335, -0.012)], at, "plastic_dark", 'z', 32, 35, turn=t)
        m.lathe([(0.0315, 0.017), (0.0335, 0.019), (0.0338, 0.029), (0.0318, 0.032), (0.0268, 0.032), (0.0262, 0.0285), (0.0262, 0.020), (0.0315, 0.017)], at, "brass", 'z', 32, 35, turn=t)
        m.lathe([(0, 0.0275), (0.018, 0.0268), (0.0264, 0.0250), (0.0264, 0.022), (0, 0.022)], at, "lens", 'z', 32, 50, turn=t)
        for i in range(12):
            a = 2 * math.pi * i / 12
            p = kit.Vector((0.0335 * math.cos(a), 0.0335 * math.sin(a), 0.024))
            c, k = math.cos(math.radians(s * 15)), math.sin(math.radians(s * 15))
            m.box((0.0026, 0.0026, 0.0085), (at[0] + p.x * c + p.z * k, at[1] + p.y, at[2] - p.x * k + p.z * c), "brass", 0.0006, 1, turn=t)
        # Leather that follows the brow, and the lug for the strap.
        m.lathe([(0.0350, -0.022), (0.0385, -0.018), (0.0375, -0.008), (0.0335, -0.004), (0.0310, -0.010), (0.0350, -0.022)], at, "leather", 'z', 32, 60, turn=t)
        m.box((0.013, 0.026, 0.005), (s * 0.0745, 0, -0.012), "brass", 0.0015, 1, turn=rot(0, s * 58))
    m.tube([(-0.0085, 0.006, 0.020), (0, 0.009, 0.023), (0.0085, 0.006, 0.020)], 0.0032, "brass", 8)
    m.tube([(-0.0085, -0.004, 0.018), (0, -0.002, 0.021), (0.0085, -0.004, 0.018)], 0.0026, "steel", 8)

    # A headset for one ear, the left. Origin: the ear; the cup looks to +X.
    m.node("Cup")
    m.lathe([(0.016, 0.000), (0.030, -0.001), (0.0365, 0.005), (0.0365, 0.012), (0.031, 0.016), (0.016, 0.016)], (0, 0, 0), "leather", 'x', 32, 60)
    m.lathe([(0.0, 0.014), (0.033, 0.014), (0.0345, 0.018), (0.0335, 0.028), (0.028, 0.034), (0.0215, 0.0355), (0.0215, 0.034), (0, 0.034)], (0, 0, 0), "plastic_dark", 'x', 32, 40)
    m.lathe([(0, 0.0372), (0.017, 0.0372), (0.0205, 0.0355), (0.0205, 0.033)], (0, 0, 0), "accent", 'x', 32, 40)
    m.torus(0.0270, 0.0016, (0.0345, 0, 0), "accent", 'x', 36, 8)
    # Yoke up to the headband.
    m.extrude([(-0.010, -0.004), (0.010, -0.004), (0.008, 0.040), (0.0065, 0.062), (-0.0065, 0.062), (-0.008, 0.040)], 0.0045, "steel", 'x', 0.0015, 1, at=(0.0375, 0, 0))
    m.cyl(0.0075, 0.006, (0.040, 0, 0), "steel", 'x', 16, 0.0015)
    # Microphone on a bent arm.
    arm = bend([(0.031, -0.012, 0.014), (0.032, -0.030, 0.040), (0.014, -0.054, 0.088), (-0.030, -0.066, 0.124)], 0.030, 8)
    m.tube(arm, 0.0026, "plastic_dark", 8)
    m.cyl(0.0085, 0.014, (0.030, -0.010, 0.012), "plastic_dark", 'x', 14, 0.002)
    m.lathe([(0, -0.012), (0.007, -0.0105), (0.0098, -0.004), (0.0102, 0.004), (0.0070, 0.0115), (0, 0.013)], arm[-1], "foam", 'x', 16, 80, turn=rot(0, 38))
    m.node("Pad")
    m.loft([(-0.006, 0.030, 0.040, 0.012, 0, 0), (-0.004, 0.036, 0.046, 0.015, 0, 0), (0.002, 0.036, 0.046, 0.015, 0, 0), (0.005, 0.028, 0.038, 0.012, 0, 0)], "leather", 5, 60, turn=rot(0, 90))
    m.extrude([(-0.009, -0.014), (0.009, -0.014), (0.0075, 0.030), (-0.0075, 0.030)], 0.004, "steel", 'x', 0.0012, 1, at=(0.0065, 0, 0))

    # A head lamp. Origin: the middle of its back.
    m.node("Lamp")
    m.loft([(-0.004, 0.056, 0.040, 0.010, 0, 0), (0.0, 0.060, 0.044, 0.012, 0, 0), (0.008, 0.058, 0.042, 0.012, 0, 0), (0.010, 0.050, 0.034, 0.010, 0, 0)], "plastic_dark", 5, 40)
    m.lathe([(0, 0.0), (0.0235, 0.0), (0.0255, 0.003), (0.0255, 0.024), (0.0240, 0.027), (0.0205, 0.027), (0.0200, 0.021), (0, 0.019)], (0, 0.001, 0.012), "plastic_dark", 'z', 32, 35, turn=rot(8))
    m.lathe([(0.0258, 0.016), (0.0268, 0.018), (0.0268, 0.0235), (0.0258, 0.0255)], (0, 0.001, 0.012), "accent", 'z', 32, 35, turn=rot(8))
    m.lathe([(0, 0.0245), (0.012, 0.0238), (0.0205, 0.0215), (0.0205, 0.0205), (0, 0.0205)], (0, 0.001, 0.012), "lamp", 'z', 32, 50, turn=rot(8))
    for s in (-1, 1):
        m.box((0.007, 0.022, 0.016), (s * 0.030, 0.0, 0.010), "steel", 0.002, 1)
        m.cyl(0.0055, 0.004, (s * 0.0345, 0.001, 0.014), "steel", 'x', 12, 0.001)
    m.cyl(0.0055, 0.007, (0.013, 0.025, 0.014), "accent", 'y', 14, 0.0015)
    m.node("Pack")
    m.loft([(-0.004, 0.052, 0.034, 0.008, 0, 0), (0.0, 0.056, 0.038, 0.010, 0, 0), (0.016, 0.054, 0.036, 0.010, 0, 0), (0.020, 0.046, 0.028, 0.008, 0, 0)], "plastic_dark", 5, 40)
    m.box((0.018, 0.003, 0.002), (0, 0.004, 0.020), "accent", 0.0008, 1)

    # What joins strap and card. Origin: where the strap ends; it hangs down to -Y.
    m.node("Clip")
    m.box((0.0205, 0.012, 0.0055), (0, 0.001, 0), "steel", 0.0012, 1)
    m.cyl(0.0035, 0.006, (0, -0.008, 0), "steel", 'y', 12, 0.0008)
    m.tube(arc_points(0.0055, 80, 400, 14, (0, -0.0155, 0), 'xy'), 0.0012, "steel", 8)
    m.box((0.0095, 0.013, 0.0032), (0, -0.0235, 0.0008), "strap", 0.0010, 1)

if __name__ == "__main__":
    game, names = sys.argv[1], sys.argv[2:]
    for name, build, folder, ao in (("wheelchair", wheelchair, "wheelchair", 0.16), ("kit", wear, "wear", 0.03)):
        if names and name not in names and not (name == "kit" and "wear" in names):
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        kit.MATS.clear()
        m = Model(name)
        build(m)
        m.export(os.path.join(game, "characters", folder), ao)
