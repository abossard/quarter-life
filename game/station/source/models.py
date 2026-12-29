"""Builds every model of the station module. Run: python models.py ../models [name …]
Needs Blender as a module (pip install bpy). All shapes are original work for Quarter-Life."""
import sys, math, random
import bpy
from kit import *

BUILD = {}
def model(f):
    BUILD[f.__name__] = f
    return f

# ---------------------------------------------------------------- screens
# Origin: middle of the glass. The glass itself (0.56 x 0.41, bulging 0.03 to +Z) is made in the game.
OPEN = (0.54, 0.39)

def bezel(m, outer, corner, cy, lip, material, depth=0.05, inner="plastic_dark"):
    """The frame round the glass: a dark slope down to the tube, then the shell's own face."""
    w, h = OPEN
    m.loft([(0.002, w, h, 0.045, 0, 0), (depth - 0.012, w + lip, h + lip, 0.055, 0, 0), (depth - 0.012, w + lip + 0.012, h + lip + 0.012, 0.06, 0, 0), (0.0, w + 0.03, h + 0.03, 0.06, 0, 0)],
           inner, 8, 50, (False, False), loop=True)
    m.loft([(depth - 0.013, w + lip - 0.001, h + lip - 0.001, 0.055, 0, 0), (depth, w + lip + 0.008, h + lip + 0.008, 0.058, 0, 0),
            (depth + 0.004, w + lip + 0.022, h + lip + 0.022, 0.06, 0, 0),
            (depth + 0.004, outer[0] - 0.024, outer[1] - 0.024, corner, 0, cy), (depth - 0.004, outer[0] - 0.006, outer[1] - 0.006, corner, 0, cy),
            (depth - 0.018, outer[0], outer[1], corner, 0, cy)], material, 8, 28, (False, False), loop=True)

@model
def crt_office(m):
    W, H, cy = 0.68, 0.565, -0.022
    bezel(m, (W, H), 0.035, cy, 0.03, "shell")
    m.loft([(0.033, W, H, 0.035, 0, cy), (-0.03, W, H, 0.035, 0, cy), (-0.031, W - 0.012, H - 0.012, 0.03, 0, cy), (-0.038, W - 0.012, H - 0.012, 0.03, 0, cy),
            (-0.039, W, H, 0.035, 0, cy), (-0.13, W, H, 0.035, 0, cy), (-0.16, W - 0.03, H - 0.03, 0.05, 0, cy), (-0.36, 0.5, 0.42, 0.06, 0, 0.0),
            (-0.375, 0.47, 0.39, 0.05, 0, 0.0), (-0.44, 0.36, 0.3, 0.04, 0, 0.0), (-0.45, 0.34, 0.28, 0.04, 0, 0.0)], "shell", 8, 28, (False, True))
    for i in range(15):                                                     # louvres, top and sides
        x = -0.245 + i * 0.035
        m.box((0.013, 0.004, 0.062), (x, cy + H / 2 - 0.0012, -0.085), "void", 0)
    for s in (-1, 1):
        for i in range(7):
            m.box((0.004, 0.012, 0.062), (s * (W / 2 - 0.0012), 0.09 - i * 0.03, -0.085), "void", 0)
    for i in range(9):
        m.box((0.24, 0.008, 0.004), (0, 0.1 - i * 0.024, -0.4495), "void", 0)
    m.box((0.12, 0.07, 0.03), (0, -0.165, -0.42), "plastic_dark")
    y = cy - H / 2 + 0.036
    m.box((0.145, 0.034, 0.006), (-0.235, y, 0.054), "plastic_dark", 0.002)       # frame for the harness badge
    for i in range(3):
        m.cyl(0.0125, 0.014, (0.115 + i * 0.038, y, 0.06), "plastic_dark", 'z', 20, 0.002, 0.0112)
        m.box((0.002, 0.009, 0.002), (0.115 + i * 0.038, y + 0.005, 0.0675), "key_light", 0)
    m.box((0.036, 0.022, 0.012), (0.292, y, 0.058), "shell", 0.004)
    m.cyl(0.0045, 0.008, (0.255, y, 0.055), "steel", 'z', 12, 0.001)
    m.cyl(0.11, 0.022, (0, cy - H / 2 - 0.010, -0.12), "plastic_dark", 'y', 32, 0.004)       # tilt foot
    m.lathe([(0, 0), (0.165, 0), (0.17, 0.004), (0.168, 0.011), (0.12, 0.019), (0, 0.019)], (0, cy - H / 2 - 0.038, -0.12), "shell", 'y', 40, 40)
    m.box((0.08, 0.055, 0.001), (0.27, cy + H / 2 - 0.05, 0.0545), "sticky", 0, turn=rot(0, 0, 5))

@model
def crt_terminal(m):
    W, H, cy = 0.70, 0.56, -0.03
    bezel(m, (W, H), 0.075, cy, 0.05, "shell", 0.062)
    m.loft([(0.046, W, H, 0.075, 0, cy), (0.01, W + 0.012, H + 0.012, 0.08, 0, cy), (-0.12, W + 0.01, H + 0.01, 0.09, 0, cy), (-0.26, 0.6, 0.5, 0.11, 0, -0.045),
            (-0.37, 0.46, 0.4, 0.11, 0, -0.06), (-0.42, 0.34, 0.3, 0.1, 0, -0.07), (-0.43, 0.3, 0.26, 0.09, 0, -0.07)], "shell", 10, 30, (False, True))
    # visor over the glass
    m.extrude([(0.135, 0.285), (0.14, 0.279), (-0.10, 0.245), (-0.16, 0.262), (-0.05, 0.272)], W - 0.07, "shell_dark", 'x', 0.005, 3)
    for s in (-1, 1):
        m.extrude([(0.137, 0.279), (-0.06, 0.262), (-0.06, 0.10), (0.05, 0.12)], 0.012, "shell_dark", 'x', 0.003, 2, at=(s * (W / 2 - 0.037), 0, 0))
    m.extrude([(0.075, 0.0), (0.055, 0.05), (-0.36, 0.05), (-0.38, 0.0)], 0.56, "shell_dark", 'x', 0.012, 3, at=(0, cy - H / 2 - 0.042, 0))   # wedge foot
    m.box((0.5, 0.012, 0.42), (0, cy - H / 2 + 0.003, -0.15), "void", 0)
    for s in (-1, 1):
        for i in range(9):
            m.box((0.012, 0.007, 0.15), (s * (W / 2 + 0.001), 0.12 - i * 0.021, -0.045), "shell_dark", 0.0015)
    y = cy - H / 2 + 0.034
    m.box((0.145, 0.032, 0.006), (-0.215, y, 0.066), "plastic_dark", 0.002)
    for i in range(5):
        m.box((0.024, 0.017, 0.012), (0.075 + i * 0.03, y, 0.067), "key_dark" if i < 4 else "key_accent", 0.003)
    m.cyl(0.0045, 0.008, (0.25, y, 0.066), "steel", 'z', 12, 0.001)
    m.cyl(0.013, 0.02, (0.285, y, 0.072), "shell_dark", 'z', 20, 0.003)

@model
def crt_iron(m):
    W, H, cy = 0.69, 0.57, -0.02
    w, h = OPEN
    m.loft([(0.002, w, h, 0.045, 0, 0), (0.035, w + 0.03, h + 0.03, 0.055, 0, 0), (0.033, w + 0.045, h + 0.045, 0.06, 0, 0), (0.0, w + 0.03, h + 0.03, 0.06, 0, 0)], "plastic_dark", 8, 50, (False, False), loop=True)
    m.loft([(0.030, w + 0.028, h + 0.028, 0.055, 0, 0), (0.046, w + 0.04, h + 0.04, 0.06, 0, 0), (0.05, w + 0.055, h + 0.055, 0.065, 0, 0),
            (0.046, w + 0.07, h + 0.07, 0.07, 0, 0), (0.034, w + 0.078, h + 0.078, 0.07, 0, 0)], "brass", 8, 40, (False, False), loop=True)      # brass ring
    m.loft([(0.034, w + 0.07, h + 0.07, 0.07, 0, 0), (0.034, W - 0.012, H - 0.012, 0.03, 0, cy), (0.026, W, H, 0.034, 0, cy), (0.006, W, H, 0.034, 0, cy),
            (0.004, W - 0.02, H - 0.02, 0.03, 0, cy)], "iron", 8, 30, (False, False), loop=True)
    m.loft([(0.006, W - 0.02, H - 0.02, 0.03, 0, cy), (-0.30, W - 0.02, H - 0.02, 0.03, 0, cy), (-0.31, W - 0.05, H - 0.05, 0.03, 0, cy)], "iron", 8, 30, (False, True))
    for s in (-1, 1):                                                       # oak cheeks with straps
        m.box((0.022, H - 0.05, 0.27), (s * (W / 2 - 0.004), cy, -0.15), "wood_oak", 0.005)
        for z in (-0.055, -0.245):
            m.box((0.006, H - 0.03, 0.026), (s * (W / 2 + 0.009), cy, z), "brass", 0.0015)
            for y in (-0.22, 0, 0.22):
                m.screw((s * (W / 2 + 0.012), cy + y, z), 0.006, "iron", 'x', s)
    for i in range(16):                                                     # rivets round the frame
        t = i / 16
        a = 2 * math.pi * t
        x, y = math.copysign(min(abs(math.cos(a)) * 0.5, W / 2 - 0.026), math.cos(a)), math.copysign(min(abs(math.sin(a)) * 0.42, H / 2 - 0.022), math.sin(a))
        m.screw((x, cy + y, 0.033), 0.0065, "brass", 'z')
    m.box((0.145, 0.032, 0.006), (-0.19, cy - H / 2 + 0.04, 0.036), "brass", 0.002)
    m.cyl(0.0045, 0.008, (0.25, cy - H / 2 + 0.04, 0.038), "steel", 'z', 12, 0.001)
    for x in (0.13, 0.19):
        m.lathe([(0, 0), (0.016, 0), (0.017, 0.004), (0.013, 0.02), (0, 0.021)], (x, cy - H / 2 + 0.04, 0.033), "bakelite", 'z', 12, 30)
    m.box((0.24, 0.32, 0.12), (0, -0.01, -0.36), "iron", 0.012, 3)                              # neck of the tube
    for i in range(7):
        m.box((0.18, 0.008, 0.004), (0, 0.08 - i * 0.026, -0.4195), "void", 0)
    for s in (-1, 1):
        m.extrude([(0.03, 0), (0.03, 0.012), (0.0, 0.035), (-0.27, 0.035), (-0.30, 0.012), (-0.30, 0)], 0.05, "iron", 'x', 0.003, 2, at=(s * 0.27, cy - H / 2 - 0.033, 0))
    # three valves in a cradle on the top
    top = cy + H / 2 + 0.062
    m.box((0.19, 0.078, 0.06), (0.15, top - 0.036, -0.17), "iron", 0.006, 3)         # a box that lifts them over the name plate
    for i in range(6):
        m.box((0.012, 0.045, 0.004), (0.08 + i * 0.028, top - 0.036, -0.1395), "void", 0)
    m.box((0.21, 0.014, 0.075), (0.15, top + 0.007, -0.17), "brass", 0.003)
    for i in range(3):
        m.cyl(0.021, 0.018, (0.085 + i * 0.065, top + 0.022, -0.17), "bakelite", 'y', 20, 0.002)
        for k in range(3):
            a = k * 2.094
            m.box((0.0035, 0.03, 0.0035), (0.085 + i * 0.065 + math.cos(a) * 0.006, top + 0.048, -0.17 + math.sin(a) * 0.006), "steel", 0)
    for z in (-0.137, -0.203):
        m.tube([(0.045, top + 0.012, z), (0.045, top + 0.10, z), (0.255, top + 0.10, z), (0.255, top + 0.012, z)], 0.0028, "steel", 6)
    m.node("Valves", (0.15, top + 0.05, -0.17))
    for i in range(3):
        m.lathe([(0.0185, 0.03), (0.0195, 0.036), (0.0195, 0.07), (0.014, 0.084), (0.004, 0.09), (0.003, 0.096), (0, 0.097)], (0.085 + i * 0.065, top, -0.17), "valve", 'y', 20, 60)

# ---------------------------------------------------------------- telephone
# Origin: middle of the foot, on the desk. The dial faces +Z.
def handset(m, colour):
    """Origin in the grip. +Y to the ear, both cups open to -Z."""
    m.node("Handset", (0, 0, 5))
    pts, radii = [], []
    for i in range(17):
        t = i / 16 * 2 - 1
        pts.append((0, t * 0.082, 5 + 0.012 - 0.018 * t * t))
        radii.append(0.0145 + 0.0035 * abs(t) ** 3)
    m.tube(pts, 0, colour, 16, radii=radii, squash=1.18)
    for s, tilt in ((1, 12), (-1, -14)):
        t = rot(90 - tilt)
        y = s * 0.09
        m.lathe([(0, 0.0195), (0.018, 0.019), (0.0255, 0.013), (0.029, 0.004), (0.0305, -0.012), (0.0315, -0.022), (0.029, -0.0265), (0.024, -0.0265), (0.020, -0.0225), (0, -0.0225)],
                (0, y, 5.0), colour, 'y', 28, 40, t)
        for k in range(9):
            a = k * 2 * math.pi / 8
            r = 0.012 if k < 8 else 0
            p = t.to_3x3() @ V(r * math.cos(a), -0.0228, r * math.sin(a))
            m.cyl(0.0021, 0.0012, (p.x, y + p.z, 5.0 - p.y), "void", 'y', 8, 0, turn=t)
    m.cyl(0.0055, 0.022, (0, -0.1235, 4.992), "rubber", 'y', 12, 0.001)
    m.node("Body")

def phone_body(m, narrow=0.2):
    side = [(0.112, 0), (0.112, 0.022), (0.098, 0.036), (-0.018, 0.092), (-0.045, 0.098), (-0.098, 0.09), (-0.112, 0.07), (-0.116, 0)]
    m.extrude(side, 0.216, "phone", 'x', 0.011, 4, shape=lambda x, y, z: (x * (1 - narrow * (y / 0.098) ** 1.2), y, z))
    m.box((0.2, 0.006, 0.21), (0, 0.0, 0), "rubber", 0.002)
    for sx in (-1, 1):                                                    # saddle: two pairs of horns
        m.box((0.034, 0.018, 0.09), (sx * 0.074, 0.101, -0.058), "phone", 0.006, 3, taper=0.86)
        for sz in (-1, 1):
            m.box((0.026, 0.034, 0.012), (sx * 0.074, 0.117, -0.058 + sz * 0.0385), "phone", 0.005, 3, turn=rot(sz * -13), taper=0.82)
        m.cyl(0.006, 0.014, (sx * 0.078, 0.111, -0.058), "steel", 'y', 14, 0.002)
    # little window for the name of the caller, on two posts behind the handset
    for sx in (-1, 1):
        m.cyl(0.0045, 0.09, (sx * 0.055, 0.125, -0.098), "brass", 'y', 10, 0.001)
    m.box((0.178, 0.05, 0.03), (0, 0.181, -0.1), "plastic_dark", 0.005, 3, turn=rot(-14))
    m.box((0.186, 0.007, 0.036), (0, 0.206, -0.106), "brass", 0.002, 2, turn=rot(-14))
    m.lathe([(0, 0.0), (0.009, 0), (0.009, 0.004), (0, 0.004)], (0.084, 0.047, 0.072), "brass", 'y', 16, 40, rot(26))

SLOPE = rot(25.8)

@model
def phone_rotary(m):
    phone_body(m)
    handset(m, "phone")
    at = (0, 0.0665, 0.042)
    m.lathe([(0.056, -0.004), (0.056, 0.0035), (0.0535, 0.006), (0.0505, 0.004), (0, 0.004)], at, "steel", 'y', 40, 40, SLOPE)
    def on(x, y, z):
        p = SLOPE.to_3x3() @ V(x, y, z)
        return (at[0] + p.x, at[1] + p.z, at[2] - p.y)
    for i in range(10):
        a = math.radians(-62 - i * 27.5)
        m.cyl(0.0088, 0.0016, on(0.0375 * math.cos(a), 0.0046, 0.0375 * math.sin(a)), "key_light", 'y', 14, 0, turn=SLOPE)
    m.box((0.006, 0.006, 0.024), on(0.0405 * math.cos(math.radians(40)), 0.012, 0.0405 * math.sin(math.radians(40))), "chrome", 0.0015, turn=SLOPE @ rot(0, 50))
    m.node("Dial", on(0, 0.0072, 0))
    holes = [circle(0.0083, 14, 0.0375 * math.cos(math.radians(-62 - i * 27.5)), 0.0375 * math.sin(math.radians(-62 - i * 27.5))) for i in range(10)]
    m.extrude(circle(0.0492, 48), 0.003, "bakelite", 'y', 0.0006, 1, at=on(0, 0.0074, 0), turn=SLOPE, holes=holes)
    m.lathe([(0.0195, 0), (0.0195, 0.003), (0.0175, 0.0042), (0, 0.0042)], on(0, 0.008, 0), "chrome", 'y', 28, 40, SLOPE)
    m.cyl(0.0155, 0.001, on(0, 0.0126, 0), "key_light", 'y', 24, 0, turn=SLOPE)
    m.box((0.010, 0.0008, 0.0022), on(0, 0.0134, 0), "key_accent", 0, turn=SLOPE @ rot(0, 38))

@model
def phone_buttons(m):
    phone_body(m, 0.14)
    handset(m, "phone")
    at = (0, 0.0665, 0.042)
    def on(x, y, z):
        p = SLOPE.to_3x3() @ V(x, y, z)
        return (at[0] + p.x, at[1] + p.z, at[2] - p.y)
    m.box((0.152, 0.008, 0.108), on(0, 0.001, 0), "plastic_dark", 0.004, 3, turn=SLOPE)
    for r in range(4):
        for c in range(3):
            m.box((0.0195, 0.011, 0.0165), on(-0.046 + c * 0.0245, 0.008, -0.036 + r * 0.0225), "key_light", 0.002, 2, turn=SLOPE, taper=0.86)
            m.box((0.005, 0.0006, 0.007), on(-0.046 + c * 0.0245, 0.0137, -0.036 + r * 0.0225), "void", 0, turn=SLOPE)
    for r in range(5):
        m.box((0.026, 0.009, 0.0125), on(0.045, 0.007, -0.038 + r * 0.0182), "key_accent" if r == 4 else "lens_white", 0.002, 2, turn=SLOPE, taper=0.9)

# ---------------------------------------------------------------- beacon and horn
@model
def beacon(m):
    """Origin: underside of the foot. Dome 0.13 to 0.27 above it."""
    m.lathe([(0, 0), (0.062, 0), (0.062, 0.008), (0.052, 0.014), (0.052, 0.05), (0.058, 0.055), (0.058, 0.064), (0, 0.064)], (0, 0, 0), "iron", 'y', 32, 35)
    m.lathe([(0.053, 0.030), (0.0545, 0.032), (0.0545, 0.040), (0.053, 0.042)], (0, 0, 0), "hazard", 'y', 32, 35)
    for i in range(6):
        a = i * math.pi / 3
        m.screw((0.055 * math.cos(a), 0.009, 0.055 * math.sin(a)), 0.005, "steel", 'y')
    for i in range(4):                                                     # cage
        a = i * math.pi / 2 + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        m.tube([(0.066 * c, 0.05, 0.066 * s), (0.068 * c, 0.08, 0.068 * s), (0.068 * c, 0.155, 0.068 * s), (0.052 * c, 0.187, 0.052 * s), (0.02 * c, 0.2, 0.02 * s), (0, 0.202, 0)], 0.0033, "steel", 6)
    for y in (0.092, 0.142):
        m.torus(0.068, 0.0028, (0, y, 0), "steel", 'y', 32, 6)
    m.cyl(0.012, 0.01, (0, 0.203, 0), "steel", 'y', 12, 0.003)
    m.node("Dome")
    prof = [(0.047, 0.064)]
    for i in range(7):                                                     # ribbed glass
        y = 0.068 + i * 0.0125
        prof += [(0.0485, y), (0.0455, y + 0.005), (0.0485, y + 0.0105)]
    prof += [(0.045, 0.161), (0.034, 0.175), (0.016, 0.183), (0, 0.185)]
    m.lathe(prof, (0, 0, 0), "dome", 'y', 36, 25)
    m.node("Reflector", (0, 0.11, 0))
    m.lathe([(0.004, -0.018), (0.02, -0.012), (0.032, 0.002), (0.036, 0.014), (0.0345, 0.0145), (0.03, 0.004), (0.018, -0.009), (0.004, -0.014)], (0, 0.112, 0), "chrome", 'z', 20, 50)
    m.lathe([(0, 0), (0.010, 0.002), (0.0125, 0.012), (0.009, 0.022), (0, 0.026)], (0, 0.10, 0.002), "bulb", 'y', 14, 60)
    m.cyl(0.014, 0.02, (0, 0.078, 0), "steel", 'y', 16, 0.002)

@model
def horn(m):
    """Origin: on the wall. The mouth looks to -Z, 0.42 away from the wall."""
    out = [(0.034, -0.10), (0.036, -0.135), (0.046, -0.19), (0.068, -0.25), (0.108, -0.31), (0.150, -0.35), (0.166, -0.362), (0.170, -0.360), (0.170, -0.354)]
    inn = [(0.164, -0.352), (0.148, -0.342), (0.104, -0.302), (0.064, -0.242), (0.044, -0.186), (0.03, -0.13), (0, -0.128)]
    m.lathe(out + inn, (0, 0.05, 0), "horn", 'z', 44, 40)
    m.lathe([(0, -0.305), (0.016, -0.30), (0.03, -0.27), (0.036, -0.235), (0.036, -0.20), (0.030, -0.198), (0.030, -0.14), (0, -0.14)], (0, 0.05, 0), "horn", 'z', 28, 40)
    m.torus(0.170, 0.0042, (0, 0.05, -0.357), "steel", 'z', 44, 8)
    m.lathe([(0, -0.028), (0.05, -0.028), (0.056, -0.036), (0.056, -0.088), (0.05, -0.096), (0.040, -0.098), (0.036, -0.112), (0, -0.112)], (0, 0.05, 0), "iron", 'z', 28, 35)
    for i in range(6):
        a = i * math.pi / 3 + 0.3
        m.box((0.006, 0.006, 0.05), (0.058 * math.cos(a), 0.05 + 0.058 * math.sin(a), -0.062), "iron", 0.001)
    m.box((0.15, 0.21, 0.012), (0, 0.02, -0.006), "iron", 0.004)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.screw((sx * 0.058, 0.02 + sy * 0.088, -0.012), 0.009, "steel", 'z', -1)
        m.box((0.008, 0.03, 0.1), (sx * 0.074, 0.05, -0.058), "steel", 0.002)
        m.cyl(0.014, 0.012, (sx * 0.082, 0.05, -0.09), "steel", 'x', 14, 0.003)
        m.tube([(sx * 0.074, 0.05, -0.09), (sx * 0.074, 0.05, -0.14), (sx * 0.05, 0.05, -0.2)], 0.005, "steel", 6)
    m.box((0.075, 0.05, 0.04), (0, -0.055, -0.03), "iron", 0.005, 3)        # junction box with the lamp
    m.torus(0.0165, 0.003, (0, -0.055, -0.05), "steel", 'z', 20, 6)
    m.tube([(0.0, -0.08, -0.03), (0.0, -0.105, -0.03), (0.0, -0.12, -0.022), (0.0, -0.16, -0.012), (0.0, -0.24, -0.012)], 0.006, "rubber", 8)
    m.tube([(0.038, -0.055, -0.03), (0.06, -0.055, -0.035), (0.065, -0.02, -0.05), (0.045, 0.012, -0.06)], 0.005, "rubber", 8)
    m.node("Lamp", (0, -0.055, -0.05))
    m.lathe([(0.0145, 0), (0.0145, -0.008), (0.010, -0.017), (0, -0.02)], (0, -0.055, -0.05), "lamp_red", 'z', 18, 60)

# ---------------------------------------------------------------- drone
@model
def drone(m):
    """A clockwork wasp-lamp the size of an orange. Origin: middle of the body. The eye looks to -Z."""
    m.lathe([(0, -0.046), (0.018, -0.044), (0.034, -0.036), (0.046, -0.02), (0.050, -0.006), (0.050, 0.006), (0.046, 0.02), (0.034, 0.036), (0.020, 0.043), (0, 0.045)], (0, 0, 0), "brass", 'y', 32, 50)
    m.lathe([(0.0495, -0.006), (0.054, -0.005), (0.054, 0.005), (0.0495, 0.006)], (0, 0, 0), "copper", 'y', 32, 35)
    for i in range(16):
        a = i * math.pi / 8
        m.lathe([(0.0022, 0), (0.0018, 0.0014), (0, 0.0018)], (0.054 * math.cos(a), 0, 0.054 * math.sin(a)), "steel", 'y', 6, 60, rot(0, 0, 0))
    m.lathe([(0.026, -0.038), (0.0285, -0.05), (0.0285, -0.06), (0.025, -0.063), (0.022, -0.06), (0.022, -0.05)], (0, 0, 0), "copper", 'z', 28, 35)   # eye socket
    m.box((0.05, 0.004, 0.022), (0, 0.027, -0.055), "copper", 0.0015, turn=rot(-22))                                                   # brow
    for s in (-1, 1):                                                     # gears for ears
        m.extrude(gear(0.024, 12, 0.005), 0.005, "copper", 'z', 0.0008, 1, at=(s * 0.0545, 0.004, 0.004), turn=rot(0, 90))
        m.cyl(0.008, 0.012, (s * 0.055, 0.004, 0.004), "steel", 'x', 12, 0.002)
        m.tube([(s * 0.026, -0.036, 0.0), (s * 0.034, -0.062, -0.004), (s * 0.028, -0.078, -0.016), (s * 0.02, -0.083, -0.018)], 0.0027, "steel", 6)   # legs
        m.cyl(0.0042, 0.006, (s * 0.034, -0.062, -0.004), "brass", 'x', 8, 0.001)
    m.tube([(0, 0.044, 0), (0, 0.072, 0)], 0.004, "steel", 8)
    m.lathe([(0.010, 0), (0.010, 0.004), (0.006, 0.010), (0, 0.010)], (0, 0.042, 0), "copper", 'y', 16, 35)
    m.tube([(0, 0.02, 0.044), (0, 0.045, 0.058), (0, 0.075, 0.056)], 0.0014, "steel", 5)                                          # aerial
    m.cyl(0.004, 0.008, (0, 0.079, 0.056), "lamp_red", 'y', 10, 0.002)
    m.tube([(0, -0.046, 0), (0, -0.066, 0)], 0.0016, "steel", 5)
    m.node("Eye", (0, 0, -0.05))
    m.lathe([(0.0225, -0.050), (0.021, -0.058), (0.014, -0.0645), (0, -0.0665)], (0, 0, 0), "eye", 'z', 24, 60)
    m.node("Rotor", (0, 0.07, 0))
    m.lathe([(0, 0.066), (0.008, 0.067), (0.008, 0.074), (0.003, 0.081), (0, 0.081)], (0, 0, 0), "steel", 'y', 14, 40)
    for i in range(3):
        m.box((0.066, 0.0016, 0.015), (0.038 * math.cos(i * 2.0944), 0.071, -0.038 * math.sin(i * 2.0944)), "brass", 0.0006, 1, turn=rot(0, math.degrees(i * 2.0944)) @ rot(16))
    m.node("Key", (0, 0, 0.05))
    m.tube([(0, 0, 0.044), (0, 0, 0.072)], 0.0035, "steel", 8)
    for s in (-1, 1):
        m.torus(0.0125, 0.0034, (s * 0.0125, 0, 0.080), "brass", 'z', 18, 7)

# ---------------------------------------------------------------- the machine that runs while a process runs
@model
def machine(m):
    """Origin: middle of the foot, on the desk. Front to +Z. 0.46 x 0.54 x 0.28."""
    W, H, D = 0.44, 0.53, 0.25
    m.box((W, H, D), (0, H / 2 + 0.012, -0.01), "machine", 0.010, 3)
    m.box((W + 0.016, 0.026, D + 0.02), (0, 0.021, -0.01), "iron", 0.004)
    m.box((W + 0.01, 0.018, D + 0.014), (0, H + 0.012, -0.01), "wood_oak", 0.004)
    f = D / 2 - 0.01
    m.box((W - 0.036, 0.262, 0.008), (0, 0.378, f + 0.002), "plastic_dark", 0.003)       # deck for the reels
    m.box((W - 0.036, 0.188, 0.008), (0, 0.142, f + 0.002), "steel", 0.003)              # panel below
    for sx in (-1, 1):
        for y in (0.055, 0.23, 0.255, 0.5):
            m.screw((sx * (W / 2 - 0.028), y, f + 0.006), 0.005, "steel")
        m.tube([(sx * (W / 2 - 0.007), 0.18, f + 0.006), (sx * (W / 2 - 0.007), 0.18, f + 0.034), (sx * (W / 2 - 0.007), 0.36, f + 0.034), (sx * (W / 2 - 0.007), 0.36, f + 0.006)], 0.005, "chrome", 8)
        m.cyl(0.012, 0.026, (sx * 0.098, 0.405, f + 0.016), "steel", 'z', 16, 0.002)
    m.box((0.075, 0.036, 0.03), (0, 0.283, f + 0.018), "brass", 0.004, 3)                # head block
    m.box((0.02, 0.024, 0.012), (0, 0.283, f + 0.036), "chrome", 0.002)
    for x, y in ((-0.075, 0.272), (0.075, 0.272), (-0.17, 0.3), (0.17, 0.3)):
        m.cyl(0.0085, 0.024, (x, y, f + 0.018), "chrome", 'z', 16, 0.002)
    m.tube([(-0.178, 0.385, f + 0.022), (-0.178, 0.303, f + 0.022), (-0.168, 0.291, f + 0.022), (-0.077, 0.263, f + 0.022), (0, 0.264, f + 0.022), (0.077, 0.263, f + 0.022), (0.168, 0.291, f + 0.022),
            (0.178, 0.303, f + 0.022), (0.178, 0.385, f + 0.022)], 0.0045, "tape", 6, squash=0.25)
    m.lathe([(0.052, 0), (0.052, 0.010), (0.046, 0.012), (0.044, 0.004), (0, 0.003)], (-0.135, 0.142, f + 0.005), "iron", 'z', 32, 35)     # fan
    for r in (0.016, 0.028, 0.04):
        m.torus(r, 0.0016, (-0.135, 0.142, f + 0.018), "steel", 'z', 28, 5)
    for i in range(2):
        m.box((0.098, 0.0032, 0.0032), (-0.135, 0.142, f + 0.018), "steel", 0, turn=rot(0, 0, 45 + 90 * i))
    m.lathe([(0.041, 0), (0.041, 0.008), (0.036, 0.010), (0.035, 0.005), (0, 0.004)], (0.142, 0.17, f + 0.005), "brass", 'z', 32, 35)      # gauge
    m.cyl(0.034, 0.002, (0.142, 0.17, f + 0.0095), "key_light", 'z', 28, 0)
    for i in range(9):
        a = math.radians(210 - i * 30)
        m.box((0.0055, 0.0012, 0.0006), (0.142 + 0.029 * math.cos(a), 0.17 + 0.029 * math.sin(a), f + 0.0108), "void", 0, turn=rot(0, 0, 210 - i * 30))
    for i in range(4):                                                    # toggles
        m.cyl(0.0055, 0.006, (0.106 + i * 0.024, 0.092, f + 0.008), "steel", 'z', 10, 0.001)
        m.box((0.0045, 0.018, 0.0045), (0.106 + i * 0.024, 0.092 + (0.006 if i % 3 else -0.006), f + 0.016), "chrome", 0.001, turn=rot(-24 if i % 3 else 24))
    for i in range(10):
        m.box((0.004, 0.09, 0.012), (W / 2 - 0.0008, 0.42, 0.065 - i * 0.017), "void", 0)
        m.box((0.004, 0.09, 0.012), (-W / 2 + 0.0008, 0.42, 0.065 - i * 0.017), "void", 0)
    m.extrude(gear(0.05, 18, 0.009), 0.012, "brass", 'z', 0.0015, 1, at=(W / 2 + 0.009, 0.17, 0.02), turn=rot(0, 90))                         # its works stick out
    m.cyl(0.012, 0.024, (W / 2 + 0.012, 0.17, 0.02), "steel", 'x', 14, 0.002)
    for name, sx in (("ReelL", -1), ("ReelR", 1)):
        x, y, z = sx * 0.1, 0.405, f + 0.026
        m.node(name, (x, y, z))
        r0, r1 = 0.032, 0.076
        holes = []
        for k in range(3):
            a0, a1 = math.radians(120 * k + 18), math.radians(120 * k + 102)
            arc = [(r1 * math.cos(a0 + (a1 - a0) * i / 8), r1 * math.sin(a0 + (a1 - a0) * i / 8)) for i in range(9)]
            holes.append(arc + [(r0 * math.cos(a1 - (a1 - a0) * i / 5), r0 * math.sin(a1 - (a1 - a0) * i / 5)) for i in range(6)])
        m.extrude(circle(0.092, 56), 0.0024, "reel", 'z', 0.0005, 1, at=(x, y, z + 0.008), holes=holes)
        m.cyl(0.068 if sx < 0 else 0.052, 0.012, (x, y, z), "tape", 'z', 40, 0.001)
        m.cyl(0.02, 0.012, (x, y, z + 0.012), "chrome", 'z', 6, 0.002)
        m.box((0.006, 0.03, 0.004), (x, y, z + 0.018), "key_accent", 0.001)
    m.node("Fan", (-0.135, 0.142, f + 0.011))
    for k in range(5):
        m.box((0.03, 0.021, 0.0014), (-0.135 + 0.023 * math.cos(k * 1.2566), 0.142 + 0.023 * math.sin(k * 1.2566), f + 0.0115), "plastic_grey", 0, turn=rot(0, 0, math.degrees(k * 1.2566)) @ rot(24))
    m.cyl(0.011, 0.007, (-0.135, 0.142, f + 0.013), "plastic_dark", 'z', 14, 0.002)
    m.node("Needle", (0.142, 0.17, f + 0.012))
    m.box((0.028, 0.0018, 0.0008), (0.142 + 0.011, 0.17, f + 0.012), "key_accent", 0)
    m.cyl(0.004, 0.003, (0.142, 0.17, f + 0.012), "void", 'z', 10, 0)
    m.node("Shaft", (0.142, 0.52, -0.02))
    m.cyl(0.018, 0.03, (0.142, H + 0.032, -0.02), "steel", 'y', 16, 0.003)

# ---------------------------------------------------------------- keyboard, tray, small things
@model
def keyboard(m):
    """Origin: middle of the foot. The space bar is at +Z."""
    m.extrude([(0.088, 0), (0.09, 0.011), (0.082, 0.016), (-0.074, 0.028), (-0.086, 0.028), (-0.09, 0.022), (-0.09, 0)], 0.47, "shell", 'x', 0.004, 3)
    t = rot(4.2)
    def key(x, z, w, material="key_light"):
        y = 0.0225 - z * 0.0755
        m.box((w - 0.0025, 0.0125, 0.0165), (x, y + 0.003, z), material, 0.0016, 1, turn=t, taper=0.80, rub=False)
    m.box((0.322, 0.004, 0.128), (-0.064, 0.0232, 0.004), "void", 0, turn=t)
    m.box((0.078, 0.004, 0.128), (0.182, 0.0232, 0.004), "void", 0, turn=t)
    for k in range(13):
        key(-0.2155 + k * 0.0243 + (0.006 if k > 0 else 0), -0.05, 0.0225, "key_accent" if k == 0 else ("key_dark" if k in (1, 2, 3, 4, 9, 10, 11, 12) else "key_light"))
    for r, (first, count, last) in enumerate(((0.0215, 13, 0.036), (0.0315, 12, 0.047), (0.037, 11, 0.062), (0.048, 10, 0.073))):
        z = -0.026 + r * 0.0193
        x = -0.225
        key(x + first / 2, z, first, "key_dark"); x += first
        for k in range(count - 1):
            key(x + 0.01075, z, 0.0215); x += 0.0215
        w = 0.0965 - x
        key(x + w / 2, z, w, "key_dark")
    x = -0.225
    for w, c in ((0.034, 1), (0.027, 1), (0.027, 1), (0.146, 0), (0.027, 1), (0.027, 1), (0.0335, 1)):
        key(x + w / 2, 0.0515, w, "key_dark" if c else "key_light"); x += w
    for r in range(5):
        for c in range(3):
            key(0.158 + c * 0.0243, -0.05 + r * 0.0252, 0.0225, "key_dark" if r == 0 or c == 2 else "key_light")
    for i in range(3):
        m.cyl(0.002, 0.002, (0.165 + i * 0.016, 0.0305, -0.0765), "led_green", 'y', 8, 0)

@model
def tray(m):
    """Pull-out board for the keyboard. Origin: middle of its top face."""
    m.box((0.60, 0.018, 0.27), (0, -0.009, 0), "plastic_grey", 0.004, 3)
    m.box((0.60, 0.012, 0.016), (0, 0.003, 0.127), "rubber", 0.005, 3)
    for s in (-1, 1):
        m.box((0.014, 0.034, 0.46), (s * 0.307, -0.006, -0.11), "steel", 0.002)
        m.screw((s * 0.314, -0.004, 0.06), 0.004, "steel", 'x', s)

@model
def mug(m):
    m.lathe([(0, 0), (0.030, 0), (0.034, 0.003), (0.0385, 0.012), (0.040, 0.05), (0.040, 0.088), (0.0385, 0.0905), (0.0365, 0.088), (0.0365, 0.05), (0.034, 0.012), (0, 0.010)], (0, 0, 0), "mug", 'y', 32, 45)
    m.tube([(0.038, 0.074, 0), (0.056, 0.076, 0), (0.066, 0.062, 0), (0.066, 0.040, 0), (0.056, 0.024, 0), (0.036, 0.022, 0)], 0.0052, "mug", 10, squash=1.4)
    m.cyl(0.0368, 0.002, (0, 0.074, 0), "coffee", 'y', 28, 0)

@model
def binders(m):
    """Four ring binders between two bookends."""
    x = -0.11
    for i, (w, h, c) in enumerate(((0.055, 0.315, "binder_a"), (0.048, 0.31, "binder_b"), (0.06, 0.32, "binder_a"), (0.04, 0.30, "binder_c"))):
        t = rot(0, 0, -5) if i == 3 else None
        px = x + w / 2 + (0.012 if i == 3 else 0)
        m.box((w, h, 0.26), (px, h / 2, 0), c, 0.004, 2, turn=t)
        m.box((w - 0.012, 0.006, 0.245), (px + (0.013 if i == 3 else 0), h - 0.002, -0.004), "paper", 0, turn=t)
        m.box((w * 0.62, 0.09, 0.002), (px, h * 0.64, 0.130), "paper", 0, turn=t)
        m.torus(0.011, 0.0022, (px, 0.055, 0.131), "steel", 'z', 16, 6)
        x += w + 0.002

@model
def bankers_lamp(m):
    """Brass foot, green shade. Origin on the desk; the shade reaches to +Z."""
    m.lathe([(0, 0), (0.082, 0), (0.084, 0.006), (0.078, 0.014), (0.03, 0.022), (0.014, 0.03), (0, 0.03)], (0, 0, 0), "brass", 'y', 40, 40)
    m.tube([(0, 0.02, -0.01), (0, 0.18, -0.02), (0, 0.27, -0.015), (0, 0.315, 0.015), (0, 0.325, 0.05)], 0.0075, "brass", 10)
    m.lathe([(0.0, 0), (0.013, 0.002), (0.017, 0.012), (0.012, 0.022), (0, 0.024)], (0, 0.17, -0.02), "brass", 'y', 20, 50)
    ring = []
    for i in range(9):
        a = math.radians(-12 + 204 * i / 8)
        ring.append((0.062 * math.cos(a), 0.05 * math.sin(a)))
    inner = [(x * 0.93, y * 0.93) for x, y in reversed(ring)]
    m.extrude(ring + inner, 0.27, "shade_green", 'x', 0.0015, 1, at=(0, 0.30, 0.06))
    for s in (-1, 1):
        m.lathe([(0, 0), (0.012, 0), (0.010, 0.012), (0, 0.016)], (s * 0.136, 0.325, 0.06), "brass", 'x', 14, 45, rot(0, 0 if s > 0 else 180))
    m.tube([(0.045, 0.295, 0.04), (0.045, 0.23, 0.04)], 0.0012, "brass", 5)
    m.lathe([(0, 0), (0.004, 0.002), (0.005, 0.008), (0, 0.014)], (0.045, 0.218, 0.04), "brass", 'y', 10, 60)
    m.node("Bulb", (0, 0.305, 0.06))
    m.tube([(-0.09, 0.305, 0.06), (0.09, 0.305, 0.06)], 0.013, "bulb", 12)

@model
def plate(m):
    """Brass name plate on two feet, with a window at its right end for the word that says how things are.
    Origin: underside, middle. Face to +Z, leaning back a little. Engraving: x -0.285 to 0.12. Window: 0.150 x 0.092 at x 0.206."""
    t = rot(-10)
    hole = [(x + 0.206, y) for x, y in rounded(0.152, 0.094, 0.006, 3)]
    m.extrude(rounded(0.60, 0.138, 0.007, 3), 0.007, "brass_plate", 'z', 0.0022, 2, at=(0, 0.083, 0), turn=t, holes=(hole,))
    m.tube([(x, y, 0.0042) for x, y in rounded(0.584, 0.122, 0.007, 3)], 0.0014, "brass", 6, True, at=(0, 0.083, 0), turn=t)
    m.tube([(x + 0.206, y, 0.0042) for x, y in rounded(0.156, 0.098, 0.007, 3)], 0.0026, "steel", 6, True, at=(0, 0.083, 0), turn=t)
    m.box((0.158, 0.100, 0.010), (0.206, 0.083 + 0.0014, -0.0085), "bakelite", 0.002, 2, turn=t)
    for s in (-1, 1):
        m.screw((s * 0.2925, 0.083, 0.0035), 0.0036, "steel")
        m.box((0.02, 0.022, 0.05), (s * 0.22, 0.011, -0.006), "iron", 0.003)

@model
def pole(m):
    """Carries the beacon. Origin: the middle of the desk's back edge at the height of its top. 0.98 high."""
    m.box((0.075, 0.085, 0.032), (0, -0.028, 0.004), "iron", 0.004)
    m.box((0.06, 0.012, 0.075), (0, 0.006, 0.03), "iron", 0.003)
    m.cyl(0.006, 0.05, (0, -0.05, 0.05), "steel", 'y', 10, 0.001)
    m.cyl(0.0165, 1.05, (0, 0.455, -0.022), "steel", 'y', 20, 0.002)
    m.lathe([(0.0165, 0), (0.024, 0.002), (0.024, 0.022), (0.0165, 0.026)], (0, 0.02, -0.022), "iron", 'y', 20, 40)
    m.lathe([(0.0165, 0), (0.022, 0.004), (0.045, 0.02), (0.056, 0.024), (0.056, 0.03), (0, 0.03)], (0, 0.95, -0.022), "iron", 'y', 28, 40)
    m.tube([(0.012, 0.95, -0.036), (0.022, 0.9, -0.04), (0.018, 0.7, -0.04), (0.021, 0.4, -0.04), (0.018, 0.1, -0.04), (0.022, -0.05, -0.04), (0.018, -0.16, -0.045)], 0.005, "rubber", 7)
    for y in (0.75, 0.45, 0.15):
        m.torus(0.0215, 0.0022, (0.004, y, -0.026), "steel", 'y', 16, 5)

@model
def cables(m):
    """What hangs behind a desk. Origin: middle of the back edge of the top, floor 0.78 below."""
    rnd = random.Random(7)
    def run(x0, z0, x1, r, material, sag, end=None):
        pts = []
        for i in range(19):
            t = i / 18
            e = t * t * (3 - 2 * t)
            y = 0.02 - 0.785 * min(1.0, t * 1.42) ** 1.35
            z = z0 - 0.055 - 0.05 * math.sin(math.pi * min(t * 1.5, 1.0)) - max(0, t - 0.7) * sag
            pts.append((x0 + (x1 - x0) * e + 0.012 * math.sin(t * 9 + x0 * 40), max(y, -0.78 + r), z))
        pts[0] = (x0, 0.012, z0 + 0.02)
        m.tube(pts, r, material, 8)
    run(-0.08, 0, -0.30, 0.0075, "rubber", 0.10)
    run(-0.02, 0, 0.10, 0.006, "rubber", 0.04)
    run(0.05, 0, 0.26, 0.007, "cable_grey", 0.12)
    run(0.10, 0, -0.05, 0.0045, "cable_orange", 0.08)
    run(0.34, 0, 0.32, 0.005, "rubber", 0.02)
    m.box((0.34, 0.042, 0.062), (0.12, -0.757, -0.12), "plastic_grey", 0.006, 3)                    # power strip
    for i in range(5):
        m.cyl(0.019, 0.004, (-0.01 + i * 0.058, -0.735, -0.12), "plastic_dark", 'y', 16, 0.001)
    m.box((0.03, 0.028, 0.03), (0.048, -0.72, -0.12), "rubber", 0.004)
    m.box((0.03, 0.028, 0.03), (0.164, -0.72, -0.12), "rubber", 0.004)
    m.box((0.16, 0.11, 0.09), (-0.24, -0.72, -0.075), "iron", 0.006, 3)                             # a transformer that hums
    for i in range(6):
        m.box((0.13, 0.005, 0.094), (-0.24, -0.755 + i * 0.014, -0.075), "void", 0)
    m.torus(0.085, 0.007, (0.36, -0.772, -0.1), "rubber", 'y', 26, 7)                               # what was too long
    m.torus(0.078, 0.007, (0.365, -0.759, -0.097), "rubber", 'y', 26, 7)

# ---------------------------------------------------------------- what TUIOS knows about a pane
@model
def queue_tray(m):
    """A tray for prompts that wait. Origin: underside, middle. Inside 0.232 x 0.312; the bottom is 0.009 high. Card on the front edge."""
    m.box((0.244, 0.005, 0.324), (0, 0.0065, 0), "wood_oak", 0.0015)
    for s in (-1, 1):
        m.extrude([(-0.165, 0.002), (0.165, 0.002), (0.165, 0.028), (0.10, 0.034), (-0.165, 0.052)], 0.009, "wood_oak", 'x', 0.002, 2, at=(s * 0.124, 0, 0))
        for z in (-0.13, 0.13):
            m.lathe([(0, 0), (0.008, 0), (0.0095, 0.003), (0.006, 0.006), (0, 0.006)], (s * 0.106, -0.002, z), "brass", 'y', 14, 45)
    m.box((0.248, 0.048, 0.009), (0, 0.026, -0.1605), "wood_oak", 0.002)
    m.extrude([(-0.124, 0.002), (0.124, 0.002), (0.124, 0.030), (0.052, 0.030), (0.040, 0.020), (-0.040, 0.020), (-0.052, 0.030), (-0.124, 0.030)], 0.009, "wood_oak", 'z', 0.002, 2, at=(0, 0, 0.1605))
    m.box((0.052, 0.018, 0.0014), (-0.086, 0.0155, 0.1660), "brass", 0.0005, 1)
    m.box((0.044, 0.0125, 0.0008), (-0.086, 0.0155, 0.1669), "paper", 0)

@model
def candle_holder(m):
    """A chamberstick with a scale behind the candle, as on a candle clock: ten marks over 0.21 m. The wax starts at 0.024."""
    m.lathe([(0, 0), (0.050, 0), (0.056, 0.003), (0.066, 0.012), (0.070, 0.019), (0.0715, 0.0185), (0.068, 0.010), (0.057, 0.0045), (0.030, 0.004), (0, 0.004)], (0, 0, 0), "brass", 'y', 40, 45)
    m.lathe([(0.013, 0.004), (0.020, 0.005), (0.017, 0.010), (0.0165, 0.022), (0.020, 0.026), (0.0205, 0.0275), (0.0185, 0.028), (0.0165, 0.0245), (0.0155, 0.022), (0, 0.022)], (0, 0, 0), "brass", 'y', 28, 45)
    m.torus(0.0165, 0.0032, (0.0835, 0.014, 0.0), "brass", 'z', 22, 8)
    m.box((0.026, 0.0022, 0.012), (0.074, 0.0175, 0), "brass", 0.0006, 1, turn=rot(0, 0, 14))
    m.box((0.014, 0.252, 0.0022), (0, 0.133, -0.052), "brass", 0.0007, 1)
    m.box((0.034, 0.006, 0.010), (0, 0.0135, -0.053), "brass", 0.0015)
    m.lathe([(0, 0), (0.005, 0.001), (0.007, 0.007), (0.0035, 0.012), (0.0045, 0.015), (0, 0.021)], (0, 0.259, -0.052), "brass", 'y', 14, 50)
    for i in range(11):
        w = 0.012 if i in (0, 5, 10) else 0.0065
        m.box((w, 0.0016, 0.0008), (0.007 - w / 2 - 0.0008, 0.0265 + 0.021 * i, -0.0506), "enamel_red" if i >= 0 and i <= 1 else "bakelite", 0)

@model
def hold_rope(m):
    """Two small stanchions with a velvet rope, as before a painting. Origin: on the desk, middle. The sign has its own model."""
    for s in (-1, 1):
        at = (s * 0.30, 0, 0)
        m.lathe([(0, 0), (0.028, 0), (0.030, 0.003), (0.027, 0.008), (0.010, 0.013), (0.0062, 0.020), (0.0055, 0.130), (0.0095, 0.132), (0.0095, 0.138), (0.006, 0.141), (0.0115, 0.150), (0.0125, 0.156), (0.0105, 0.163), (0, 0.169)], at, "brass", 'y', 26, 40)
        m.torus(0.0075, 0.0014, (s * 0.289, 0.1325, 0), "brass", 'z', 14, 6)
    pts, radii = [], []
    for i in range(33):
        t = i / 32 * 2 - 1
        pts.append((t * 0.281, 0.132 - 0.032 * (1 - t * t), 0))
        radii.append(0.0088 * (1 - 0.35 * max(0, abs(t) - 0.93) / 0.07))
    m.tube(pts, 0, "velvet", 12, radii=radii)
    for s in (-1, 1):
        m.cyl(0.0098, 0.018, (s * 0.274, 0.1305, 0), "brass", 'x', 16, 0.002, turn=rot(0, 0, s * 14))

@model
def hold_sign(m):
    """Hangs on the rope. Origin: the top of its two rings. The face is 0.196 x 0.082, to +Z, its middle 0.058 lower."""
    m.box((0.208, 0.094, 0.005), (0, -0.058, 0), "brass", 0.0018, 2)
    m.box((0.198, 0.084, 0.002), (0, -0.058, 0.0022), "enamel_white", 0.0004, 1)
    for s in (-1, 1):
        m.torus(0.010, 0.0014, (s * 0.075, -0.003, 0), "brass", 'x', 16, 6)
        m.box((0.010, 0.006, 0.004), (s * 0.075, -0.0125, 0), "brass", 0.001)

@model
def register(m):
    """Prints a slip for each command that finished and rings. Origin: underside, middle. Slot: 0.092 wide at (-0.028, 0.080, -0.008)."""
    m.extrude([(0.075, 0.004), (0.075, 0.026), (0.052, 0.050), (0.004, 0.078), (-0.050, 0.078), (-0.068, 0.062), (-0.068, 0.004)], 0.118, "register", 'x', 0.006, 3, at=(-0.028, 0, 0))
    m.box((0.186, 0.012, 0.158), (0.004, 0.008, 0.002), "iron", 0.004, 3)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.cyl(0.008, 0.004, (0.004 + sx * 0.08, 0.001, sz * 0.066), "rubber", 'y', 12, 0.001)
    m.box((0.100, 0.006, 0.010), (-0.028, 0.0795, -0.008), "void", 0)                                   # slot, and the toothed bar one tears against
    m.box((0.104, 0.007, 0.0025), (-0.028, 0.0825, -0.0012), "chrome", 0.0006, 1)
    m.cyl(0.013, 0.128, (-0.028, 0.076, -0.030), "rubber", 'x', 20, 0.002)
    for s in (-1, 1):
        m.lathe([(0, 0), (0.017, 0), (0.0185, 0.003), (0.0185, 0.011), (0.0165, 0.014), (0, 0.015)], (-0.028 + s * 0.066, 0.076, -0.030), "bakelite", 'x', 18, 30, rot(0, 0 if s > 0 else 180))
    for i in range(5):
        m.box((0.013, 0.007, 0.009), (-0.064 + i * 0.018, 0.0405, 0.0635), "key_light" if i < 4 else "key_accent", 0.002, 2, turn=rot(-46))
    m.cyl(0.032, 0.006, (0.066, 0.017, 0.026), "bakelite", 'y', 28, 0.002)
    m.cyl(0.004, 0.022, (0.066, 0.028, 0.026), "steel", 'y', 10, 0.0005)
    m.node("Bell", (0.066, 0.024, 0.026))
    m.lathe([(0.0335, 0.0), (0.0345, 0.002), (0.0325, 0.012), (0.026, 0.0215), (0.015, 0.027), (0.0055, 0.0285), (0, 0.0285)], (0.066, 0.024, 0.026), "brass", 'y', 36, 60)
    m.lathe([(0, 0), (0.0035, 0), (0.0035, 0.007), (0.0075, 0.009), (0.0075, 0.013), (0.004, 0.0155), (0, 0.016)], (0.066, 0.0525, 0.026), "steel", 'y', 18, 45)

@model
def recorder(m):
    """A portable tape recorder that stands on its foot, front to +Z. Origin: underside, middle."""
    m.box((0.262, 0.205, 0.094), (0, 0.112, 0), "leather", 0.010, 3)
    m.box((0.244, 0.187, 0.006), (0, 0.112, 0.0462), "machine_grey", 0.003, 2)
    for s in (-1, 1):
        m.box((0.04, 0.010, 0.088), (s * 0.092, 0.005, 0), "rubber", 0.003)
        m.box((0.012, 0.207, 0.097), (s * 0.108, 0.112, 0), "leather_dark", 0.002)
        m.torus(0.0085, 0.0018, (s * 0.092, 0.221, 0), "brass", 'z', 14, 6)
    m.tube([(-0.092, 0.226, 0), (-0.078, 0.243, 0), (-0.03, 0.249, 0), (0.03, 0.249, 0), (0.078, 0.243, 0), (0.092, 0.226, 0)], 0.0072, "leather_dark", 10, squash=0.6)
    m.tube([(-0.052 - 0.036, 0.119, 0.054), (-0.040, 0.0745, 0.054), (0.040, 0.0745, 0.054), (0.052 + 0.036, 0.119, 0.054)], 0.0016, "tape", 5, squash=2.2)
    m.box((0.050, 0.030, 0.012), (0, 0.078, 0.053), "chrome", 0.003)                                    # heads
    for i in range(4):
        m.box((0.020, 0.012, 0.012), (-0.084 + i * 0.025, 0.040, 0.053), "key_accent" if i == 3 else "key_dark", 0.002)
    m.box((0.060, 0.034, 0.004), (0.062, 0.043, 0.050), "void", 0.002)                                  # level meter
    m.box((0.050, 0.025, 0.002), (0.062, 0.043, 0.0522), "paper", 0)
    m.box((0.0014, 0.018, 0.0012), (0.070, 0.041, 0.0538), "enamel_red", 0, turn=rot(0, 0, -28))
    m.torus(0.0092, 0.0022, (0, 0.190, 0.050), "steel", 'z', 18, 6)
    for name, x in (("ReelL", -0.060), ("ReelR", 0.060)):
        y, z = 0.142, 0.0565
        m.node(name, (x, y, z))
        for dz in (-0.005, 0.005):
            m.extrude(circle(0.047, 40), 0.0014, "reel", 'z', 0, at=(x, y, z + dz), holes=[circle(0.0125, 14, 0.0265 * math.cos(a), 0.0265 * math.sin(a)) for a in (0.5, 0.5 + 2.0944, 0.5 + 4.18879)])
        m.cyl(0.037 if name == "ReelL" else 0.027, 0.008, (x, y, z), "tape", 'z', 32, 0)
        m.cyl(0.0095, 0.015, (x, y, z + 0.001), "steel", 'z', 18, 0.002)
        for k in range(3):
            a = k * 2.0944
            m.box((0.003, 0.009, 0.004), (x + 0.0065 * math.cos(a), y + 0.0065 * math.sin(a), z + 0.0085), "chrome", 0.0005, 1, turn=rot(0, 0, math.degrees(a) + 90))
    m.node("Lamp", (0, 0.190, 0.050))
    m.lathe([(0.0088, 0), (0.0088, 0.006), (0.006, 0.0125), (0, 0.0145)], (0, 0.190, 0.050), "lamp_red", 'z', 18, 60)

@model
def speaking_tube(m):
    """A voice pipe that comes up behind the desk. Origin: the back edge of the top. Mouth at (0, 0.352, 0.012), to +Z and a little up."""
    m.tube([(0, -0.74, -0.034), (0, 0.0, -0.034), (0, 0.24, -0.034), (0, 0.30, -0.033), (0, 0.332, -0.024), (0, 0.346, -0.008)], 0.0125, "brass", 16)
    t = rot(-14)
    m.lathe([(0.0125, -0.022), (0.014, -0.010), (0.019, 0.002), (0.029, 0.012), (0.0375, 0.017), (0.0395, 0.0195), (0.0375, 0.0215), (0.033, 0.019), (0.022, 0.010), (0.014, -0.002), (0.011, -0.012), (0, -0.012)], (0, 0.352, 0.004), "brass", 'z', 32, 50, t)
    for y in (0.05, 0.225):
        m.lathe([(0.0125, 0), (0.0165, 0.001), (0.0165, 0.013), (0.0125, 0.014)], (0, y, -0.034), "copper", 'y', 20, 35)
    m.box((0.046, 0.05, 0.010), (0, -0.026, -0.016), "iron", 0.002)
    m.box((0.050, 0.010, 0.050), (0, 0.004, 0.004), "iron", 0.002)
    m.box((0.092, 0.040, 0.004), (0, 0.276, -0.014), "brass", 0.0016, 2)
    m.box((0.084, 0.032, 0.002), (0, 0.276, -0.0125), "enamel_white", 0.0006, 1)
    for s in (-1, 1):
        m.box((0.006, 0.012, 0.012), (s * 0.010, 0.3945, 0.0095), "brass", 0.001)
    m.node("Lid", (0, 0.3965, 0.0165))
    m.cyl(0.0035, 0.032, (0, 0.3965, 0.0165), "steel", 'x', 10, 0.0008)
    m.lathe([(0, 0.010), (0.006, 0.010), (0.009, 0.006), (0.030, 0.0045), (0.040, 0.003), (0.0415, 0.0005), (0.040, -0.001), (0, -0.001)], (0, 0.352 + 0.0055, 0.0265), "brass", 'z', 32, 45, t)
    m.box((0.014, 0.018, 0.0035), (0, 0.3915, 0.0195), "brass", 0.001, 2, turn=t)
    m.tube([(0, 0.327, 0.0325), (0, 0.322, 0.040), (0, 0.314, 0.040)], 0.0022, "brass", 7)

@model
def disk_rack(m):
    """Steps for eight disks, like a card file. Origin: underside, middle. Step i holds a disk at z = 0.044 - i * 0.0135, y = 0.012 + i * 0.0045."""
    outline = [(0.062, 0.0)]
    for i in range(8):
        z, y = 0.044 - i * 0.0135, 0.010 + i * 0.0045
        outline += [(z + 0.0115, y + (0.006 if i == 0 else 0.0)), (z + 0.0035, y + 0.0045)]
    outline += [(-0.062, 0.050), (-0.070, 0.050), (-0.070, 0.0)]
    m.extrude(outline, 0.092, "machine_grey", 'x', 0, at=(0, 0, 0))
    for s in (-1, 1):
        m.extrude([(0.066, 0.0), (0.066, 0.026), (0.052, 0.036), (-0.060, 0.074), (-0.072, 0.074), (-0.072, 0.0)], 0.005, "machine_grey", 'x', 0.0012, 2, at=(s * 0.0505, 0, 0))
    m.box((0.050, 0.0165, 0.0016), (0, 0.0115, 0.0632), "brass", 0.0005, 1, turn=rot(-6))
    m.box((0.043, 0.0115, 0.0010), (0, 0.0116, 0.0642), "paper", 0, turn=rot(-6))

@model
def disk(m):
    """A floppy disk that stands, leaning back by 12 degrees. Origin: its lower edge, middle; label to +Z."""
    t = rot(-12)
    m.extrude([(-0.045, 0.0), (0.045, 0.0), (0.045, 0.088), (0.039, 0.094), (-0.045, 0.094)], 0.0032, "plastic_dark", 'z', 0.0007, 1, turn=t)
    up = lambda x, y, z: (x, y * math.cos(math.radians(12)) + z * math.sin(math.radians(12)), z * math.cos(math.radians(12)) - y * math.sin(math.radians(12)))
    m.box((0.070, 0.048, 0.0006), up(0, 0.066, 0.0018), "paper", 0, turn=t)
    m.box((0.070, 0.011, 0.0008), up(0, 0.0845, 0.0019), "key_accent", 0, turn=t)
    m.box((0.040, 0.027, 0.0008), up(0.004, 0.0145, 0.0019), "steel", 0, turn=t)
    m.box((0.010, 0.018, 0.0010), up(0.013, 0.0145, 0.0021), "void", 0, turn=t)

@model
def mast(m):
    """A thin mast for a pennant, clamped to the beacon's pole. Origin: that of the pole. The pennant's hoist is at y 1.60 to 1.82."""
    m.tube([(0, 0.62, -0.062), (0, 1.0, -0.092), (0, 1.35, -0.094), (0, 1.845, -0.094)], 0.0055, "brass", 10)
    m.lathe([(0, 0), (0.008, 0.002), (0.0115, 0.012), (0.006, 0.020), (0.0045, 0.026), (0.0085, 0.040), (0.0035, 0.060), (0, 0.072)], (0, 1.84, -0.094), "brass", 'y', 16, 50)
    for y, z in ((0.64, -0.041), (0.80, -0.049)):
        m.box((0.044, 0.022, 0.052 + (y - 0.64) * 0.1), (0, y, z), "iron", 0.003)
    for y in (1.62, 1.80):
        m.torus(0.0085, 0.0016, (0, y, -0.094), "steel", 'y', 14, 6)

@model
def tag(m):
    """A brass luggage tag on a chain. Origin: the ring. The face is 0.108 x 0.050, to +Z, its middle 0.050 lower."""
    m.extrude([(-0.045, -0.075), (0.045, -0.075), (0.054, -0.066), (0.054, -0.034), (0.045, -0.025), (0.012, -0.025), (0.006, -0.014), (-0.006, -0.014), (-0.012, -0.025), (-0.045, -0.025), (-0.054, -0.034), (-0.054, -0.066)],
              0.0026, "brass_plate", 'z', 0.0008, 1, holes=[circle(0.0028, 10, 0, -0.0195)])
    m.torus(0.0095, 0.0011, (0, -0.0095, 0), "steel", 'z', 14, 5)

# ---------------------------------------------------------------- for the walls of a room
@model
def board_frame(m):
    """Frame of the task board, 2.72 x 1.72 outside. Origin: middle of the board, on the wall; the front looks to +Z. Cork: 2.60 x 1.42 below a header of 0.18."""
    W, H, w = 2.72, 1.72, 0.060
    for s in (-1, 1):
        m.box((w, H, 0.045), (s * (W - w) / 2, 0, 0.0225), "wood_oak", 0.007, 3)
        m.box((W - 2 * w + 0.004, w, 0.043), (0, s * (H - w) / 2, 0.0215), "wood_oak", 0.007, 3)
    m.box((W - 2 * w, 0.016, 0.034), (0, 0.6175, 0.017), "brass", 0.004)
    for x in (-0.65, 0, 0.65):
        m.box((0.010, 1.41, 0.010), (x, -0.09, 0.013), "brass", 0.002)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.box((0.105, 0.105, 0.003), (sx * (W / 2 - 0.0525), sy * (H / 2 - 0.0525), 0.0462), "iron", 0.001)
            for dx, dy in ((0.018, 0.018), (0.085, 0.018), (0.018, 0.085)):
                m.screw((sx * (W / 2 - dx), sy * (H / 2 - dy), 0.0475), 0.006, "steel")
    m.box((W - 2 * w - 0.10, 0.018, 0.075), (0, -H / 2 + w + 0.009, 0.045), "wood_oak", 0.004)                 # ledge with the odd pin and a piece of chalk
    m.box((0.70, 0.030, 0.030), (0, H / 2 + 0.115, 0.23), "brass", 0.006, 3)                           # a lamp as over a painting
    m.extrude([(0.262, H / 2 + 0.085), (0.252, H / 2 + 0.13), (0.222, H / 2 + 0.145), (0.198, H / 2 + 0.13), (0.190, H / 2 + 0.085), (0.196, H / 2 + 0.085), (0.203, H / 2 + 0.127), (0.222, H / 2 + 0.139), (0.247, H / 2 + 0.127), (0.256, H / 2 + 0.085)], 0.72, "brass", 'x', 0.001, 1)
    for s in (-1, 1):
        m.tube([(s * 0.24, H / 2 - 0.02, 0.03), (s * 0.24, H / 2 + 0.07, 0.05), (s * 0.24, H / 2 + 0.15, 0.12), (s * 0.24, H / 2 + 0.145, 0.22)], 0.008, "brass", 10)
    m.node("Bulb", (0, H / 2 + 0.105, 0.226))
    m.tube([(-0.30, H / 2 + 0.105, 0.226), (0.30, H / 2 + 0.105, 0.226)], 0.011, "bulb", 12)

@model
def card_pin(m):
    """A push pin. Origin: where it goes into the card; the head to +Z."""
    m.lathe([(0, 0.026), (0.0095, 0.026), (0.0115, 0.024), (0.0115, 0.021), (0.0075, 0.018), (0.0065, 0.009), (0.0125, 0.005), (0.0135, 0.0025), (0.0125, 0.0008), (0, 0.0008)], (0, 0, 0), "pin", 'z', 18, 40)

@model
def banner_rod(m):
    """Carries the guild's banner. Origin: on the wall, at the rod's height; the rod is 0.105 in front of it, 1.10 long."""
    m.cyl(0.014, 1.10, (0, 0, 0.105), "wood_oak", 'x', 18, 0.002)
    for s in (-1, 1):
        m.lathe([(0.014, 0), (0.021, 0.002), (0.021, 0.012), (0.014, 0.016), (0.013, 0.026), (0.030, 0.046), (0.026, 0.066), (0.010, 0.084), (0.006, 0.108), (0, 0.118)], (s * 0.545, 0, 0.105), "brass", 'x', 22, 45, rot(0, 0 if s > 0 else 180))
        m.box((0.055, 0.17, 0.012), (s * 0.40, -0.03, 0.006), "iron", 0.003)
        m.tube([(s * 0.40, -0.09, 0.008), (s * 0.40, -0.085, 0.06), (s * 0.40, -0.05, 0.095), (s * 0.40, -0.018, 0.105)], 0.007, "iron", 8)
        m.tube(arc_points(0.0185, 180, 360, 10, (s * 0.40, 0, 0.105)), 0.006, "iron", 8)
        for y in (-0.095, 0.035):
            m.screw((s * 0.40, y, 0.012), 0.007, "steel")

@model
def slate(m):
    """The guild's tally. Origin: middle of the upper edge, on the wall, front to +Z. Slate 0.94 x 0.66."""
    m.box((0.96, 0.68, 0.012), (0, -0.37, 0.010), "slate", 0)
    for s in (-1, 1):
        m.box((0.045, 0.74, 0.030), (s * 0.4825, -0.37, 0.015), "wood_oak", 0.005, 2)
        m.box((0.922, 0.045, 0.028), (0, -0.37 + s * 0.3475, 0.014), "wood_oak", 0.005, 2)
        m.tube([(s * 0.40, 0.0, 0.02), (s * 0.40, 0.17, 0.024)], 0.004, "rubber", 6)
        m.cyl(0.006, 0.034, (s * 0.40, 0.172, 0.016), "iron", 'z', 10, 0.001)
        m.cyl(0.013, 0.005, (s * 0.40, 0.172, 0.034), "iron", 'z', 14, 0.0015)
    m.box((0.55, 0.014, 0.05), (0, -0.733, 0.045), "wood_oak", 0.003)
    m.cyl(0.006, 0.06, (0.14, -0.7205, 0.05), "paper", 'x', 10, 0.0015)

# ---------------------------------------------------------------- furniture
@model
def desk_oak(m):
    """A refectory table with iron straps. Origin: floor under the middle of the front edge; top at 0.78."""
    rnd = random.Random(5)
    D, top = 0.90, 0.78
    z = 0.0
    for i, d in enumerate((0.21, 0.235, 0.22, 0.231)):
        m.box((2.0 - rnd.uniform(0, 0.02), 0.056, d - 0.004), (rnd.uniform(-0.004, 0.004), top - 0.028, z - d / 2), "wood_oak", 0.006, 2)
        z -= d
    for sx in (-1, 1):
        x = sx * 0.80
        m.box((0.10, 0.06, 0.80), (x, top - 0.086, -0.45), "wood_oak", 0.008)
        m.box((0.12, 0.075, 0.76), (x, 0.0375, -0.45), "wood_oak", 0.014, 3)
        for zz in (-0.24, -0.66):
            m.lathe([(0.044, 0.07), (0.047, 0.09), (0.034, 0.115), (0.050, 0.17), (0.058, 0.25), (0.050, 0.34), (0.033, 0.42), (0.030, 0.47), (0.040, 0.50), (0.040, 0.52), (0.031, 0.55), (0.046, 0.6), (0.046, 0.665)], (x, 0, zz), "wood_oak", 'y', 24, 30)
        for zz in (-0.055, -0.845):                                         # straps over the edge
            m.box((0.07, 0.006, 0.105), (x, top + 0.0022, zz), "iron", 0.002)
            m.box((0.07, 0.068, 0.006), (x, top - 0.032, 0.003 if zz > -0.5 else -0.903), "iron", 0.002)
            m.screw((x, top + 0.005, zz), 0.011, "iron", 'y')
    m.box((1.62, 0.09, 0.04), (0, 0.29, -0.45), "wood_oak", 0.006)
    for sx in (-1, 1):
        m.box((0.026, 0.13, 0.05), (sx * 0.875, 0.29, -0.45), "wood_oak", 0.005, taper=0.8)

@model
def desk_bench(m):
    """A lab bench on a steel frame, with a drawer block. Top at 0.78."""
    top = 0.78
    m.box((2.0, 0.036, 0.90), (0, top - 0.018, -0.45), "bench_top", 0.003)
    m.box((2.006, 0.03, 0.012), (0, top - 0.019, 0.002), "steel", 0.002)
    m.box((1.94, 0.05, 0.84), (0, top - 0.061, -0.46), "bench_frame", 0.004)
    for sx in (-1, 1):
        for zz in (-0.08, -0.82):
            m.box((0.048, 0.70, 0.048), (sx * 0.94, 0.36, zz), "bench_frame", 0.004)
            m.cyl(0.03, 0.014, (sx * 0.94, 0.007, zz), "rubber", 'y', 16, 0.003)
        m.box((0.03, 0.03, 0.72), (sx * 0.94, 0.16, -0.45), "bench_frame", 0.003)
    m.box((1.86, 0.03, 0.03), (0, 0.16, -0.82), "bench_frame", 0.003)
    m.box((1.86, 0.03, 0.03), (0, 0.55, -0.82), "bench_frame", 0.003)
    for s in (-1, 1):
        m.tube([(s * 0.92, 0.18, -0.82), (0, 0.54, -0.835)], 0.008, "steel", 8)
    m.box((0.44, 0.40, 0.62), (0.68, 0.505, -0.40), "machine", 0.006, 3)                              # drawers
    for i in range(3):
        y = 0.64 - i * 0.128
        m.box((0.41, 0.118, 0.014), (0.68, y, -0.086), "machine", 0.004)
        m.tube([(0.61, y + 0.01, -0.08), (0.61, y + 0.01, -0.055), (0.75, y + 0.01, -0.055), (0.75, y + 0.01, -0.08)], 0.005, "chrome", 8)
        m.box((0.075, 0.026, 0.004), (0.68, y - 0.03, -0.079), "brass", 0.001)
        m.box((0.066, 0.018, 0.002), (0.68, y - 0.03, -0.0765), "paper", 0)

@model
def desk_planks(m):
    """Boards for two barrels. Origin as the other desks; underside at 0.73."""
    rnd = random.Random(11)
    z = 0.0
    for i, d in enumerate((0.19, 0.17, 0.185, 0.175, 0.18)):
        w = 2.0 - rnd.uniform(0.0, 0.07)
        m.box((w, 0.046, d - 0.006), (rnd.uniform(-0.015, 0.015), 0.757 - rnd.uniform(0, 0.002), z - d / 2), "wood_plank", 0.005, 2, turn=rot(0, rnd.uniform(-0.25, 0.25)))
        z -= d
    for x in (-0.47, 0.47):
        m.box((0.085, 0.03, 0.84), (x, 0.719, -0.45), "wood_plank", 0.005)
    for x in (-0.62, 0.62, -0.47, 0.47):
        z = 0.0
        for d in (0.19, 0.17, 0.185, 0.175, 0.18):
            m.screw((x + rnd.uniform(-0.01, 0.01), 0.7795, z - d / 2 + rnd.uniform(-0.03, 0.03)), 0.0065, "iron", 'y'); z -= d

@model
def desk_steel(m):
    """A pedestal desk in grey steel with a linoleum top. Top at 0.78."""
    top = 0.78
    m.loft([(0, 2.0, 0.90, 0.03, 0, 0), (0.028, 2.0, 0.90, 0.03, 0, 0)], "bench_top", 5, 30, (True, True), at=(0, top - 0.030, -0.45), turn=rot(-90))
    m.loft([(0, 2.008, 0.908, 0.034, 0, 0), (0.024, 2.008, 0.908, 0.034, 0, 0)], "chrome", 5, 30, (False, False), at=(0, top - 0.028, -0.45), turn=rot(-90))
    m.box((1.9, 0.5, 0.02), (0, 0.48, -0.86), "bench_frame", 0.004)                                     # modesty panel
    for sx in (-1, 1):
        m.box((0.46, 0.62, 0.80), (sx * 0.735, 0.44, -0.455), "bench_frame", 0.008, 3)
        m.box((0.42, 0.10, 0.74), (sx * 0.735, 0.085, -0.455), "void", 0)
        for zz in (-0.1, -0.8):
            for dx in (-0.19, 0.19):
                m.box((0.04, 0.13, 0.04), (sx * 0.735 + dx, 0.065, zz), "chrome", 0.004, taper=1.0)
        hs = (0.17, 0.17, 0.24) if sx > 0 else (0.13, 0.225, 0.225)
        y = 0.742
        for h in hs:
            m.box((0.43, h - 0.012, 0.014), (sx * 0.735, y - h / 2, -0.052), "bench_frame", 0.004)
            m.box((0.12, 0.016, 0.018), (sx * 0.735, y - 0.035, -0.04), "chrome", 0.004)
            y -= h
        m.cyl(0.007, 0.006, (sx * 0.735 + 0.18, 0.72, -0.044), "chrome", 'z', 12, 0.001)

@model
def chair_office(m):
    """Swivel chair. Origin: floor under the middle of the seat; the sitter faces -Z. Seat at 0.46."""
    m.lathe([(0.024, 0.09), (0.024, 0.20), (0.0165, 0.205), (0.0165, 0.375)], (0, 0, 0), "chrome", 'y', 18, 35)
    m.lathe([(0, 0.075), (0.045, 0.075), (0.045, 0.115), (0.032, 0.128), (0, 0.128)], (0, 0, 0), "plastic_dark", 'y', 24, 35)
    for i in range(5):
        a = 72 * i + 18
        c, s = math.cos(math.radians(a)), -math.sin(math.radians(a))
        m.extrude([(0.03, 0.082), (0.03, 0.118), (0.27, 0.085), (0.285, 0.076), (0.285, 0.062), (0.26, 0.062)], 0.034, "plastic_dark", 'z', 0.006, 2, turn=rot(0, a))
        x, z = 0.27 * c, 0.27 * s
        for o in (-0.013, 0.013):
            t = rot(0, a + 37 * i)
            p = t.to_3x3() @ V(0, 0, o)
            m.cyl(0.026, 0.016, (x + p.x, 0.026, z - p.y), "rubber", 'z', 18, 0.004, turn=t)
        m.cyl(0.007, 0.03, (x, 0.055, z), "steel", 'y', 10, 0.001)
    m.node("Top")
    m.box((0.22, 0.03, 0.24), (0, 0.385, 0.01), "plastic_dark", 0.006)
    m.tube([(0.10, 0.388, 0.03), (0.2, 0.386, 0.03), (0.235, 0.38, 0.03)], 0.006, "steel", 8)
    m.cyl(0.012, 0.04, (0.245, 0.379, 0.03), "plastic_dark", 'x', 12, 0.004)
    def cushion(w, d, h, cy, material, turn=None, at=(0, 0, 0)):
        rings = []
        for k, (t, s) in enumerate(((0.0, 0.90), (0.18, 0.975), (0.5, 1.0), (0.74, 0.985), (0.9, 0.93), (0.97, 0.84), (1.0, 0.66))):
            rings.append((t * h, w * s, d * s, min(w, d) * 0.24 * s, 0, 0))
        m.loft(rings, material, 7, 60, (True, True), at=at, turn=turn)
    cushion(0.47, 0.45, 0.075, 0, "cloth", rot(-90), (0, 0.392, 0.0))
    m.loft([(0, 0.46, 0.44, 0.1, 0, 0), (0.016, 0.478, 0.458, 0.11, 0, 0)], "plastic_dark", 7, 50, (True, True), at=(0, 0.383, 0.0), turn=rot(-90))
    m.extrude([(0.08, 0.372), (0.08, 0.385), (0.25, 0.388), (0.276, 0.41), (0.306, 0.72), (0.318, 0.72), (0.29, 0.395), (0.262, 0.372)], 0.055, "steel", 'x', 0.003, 2)
    cushion(0.43, 0.36, 0.065, 0, "cloth", rot(180) @ rot(-7), (0, 0.80, 0.285))
    m.loft([(0, 0.42, 0.35, 0.1, 0, 0), (0.014, 0.435, 0.365, 0.11, 0, 0)], "plastic_dark", 7, 50, (True, True), at=(0, 0.802, 0.302), turn=rot(180) @ rot(-7))

@model
def chair_oak(m):
    """A plank chair with a pointed-arch back. Seat at 0.46."""
    m.box((0.45, 0.035, 0.43), (0, 0.4425, 0), "wood_oak", 0.010, 3)
    for sx in (-1, 1):
        m.lathe([(0.018, 0), (0.021, 0.03), (0.026, 0.12), (0.020, 0.2), (0.028, 0.22), (0.020, 0.24), (0.026, 0.36), (0.024, 0.43)], (sx * 0.185, 0, -0.17), "wood_oak", 'y', 16, 30)
        m.box((0.042, 0.92, 0.036), (sx * 0.195, 0.46 + 0.02, 0.20), "wood_oak", 0.006, 2, turn=rot(5))
        m.box((0.026, 0.034, 0.36), (sx * 0.188, 0.15, 0.005), "wood_oak", 0.005)
        m.lathe([(0.0, 0.0), (0.022, 0.004), (0.026, 0.02), (0.018, 0.036), (0, 0.042)], (sx * 0.195, 0.935, 0.242), "brass", 'y', 14, 50)
    m.box((0.35, 0.03, 0.026), (0, 0.17, 0.0), "wood_oak", 0.005)
    m.box((0.35, 0.05, 0.024), (0, 0.40, -0.18), "wood_oak", 0.004)
    # back board with a window in the shape of a pointed arch
    w, y0, y1 = 0.175, 0.0, 0.40
    outline = [(-w, y0), (w, y0), (w, y1 - 0.08), (0.10, y1 - 0.03), (0, y1 + 0.02), (-0.10, y1 - 0.03), (-w, y1 - 0.08)]
    def lancet(cx, hw, b, t):
        pts = [(cx - hw, b), (cx + hw, b), (cx + hw, t)]
        for i in range(1, 6):
            a = math.radians(60 * i / 6); pts.append((cx - hw + 2 * hw * math.cos(a), t + 2 * hw * math.sin(a)))
        pts.append((cx, t + 2 * hw * math.sin(math.radians(60))))
        for i in range(5, 0, -1):
            a = math.radians(60 * i / 6); pts.append((cx + hw - 2 * hw * math.cos(a), t + 2 * hw * math.sin(a)))
        return pts + [(cx - hw, t)]
    m.extrude(outline, 0.026, "wood_oak", 'z', 0.004, 2, at=(0, 0.535, 0.216), turn=rot(5), holes=[lancet(-0.085, 0.038, 0.07, 0.20), lancet(0.085, 0.038, 0.07, 0.20), circle(0.03, 18, 0, 0.33)])

if __name__ == "__main__":
    folder, names = sys.argv[1], sys.argv[2:]
    for name, f in BUILD.items():
        if names and name not in names: continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        MATS.clear()
        m = Model(name)
        f(m)
        m.export(folder, {"drone": 0.04, "queue_tray": 0.06, "candle_holder": 0.05, "hold_rope": 0.05, "hold_sign": 0.04, "register": 0.06, "recorder": 0.06, "speaking_tube": 0.06, "disk_rack": 0.05, "disk": 0.02, "tag": 0.03, "card_pin": 0.02, "board_frame": 0.10, "phone_rotary": 0.06, "phone_buttons": 0.06, "mug": 0.05, "desk_oak": 0.3, "desk_bench": 0.3, "desk_planks": 0.2, "desk_steel": 0.3, "chair_office": 0.2, "chair_oak": 0.25}.get(name, 0.12))
