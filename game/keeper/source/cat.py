"""Makes the cat that sleeps on the ledger. Run with Blender's Python module:  python cat.py ../models/cat.glb

The cat is a field of distances: round bones along a curl, joined softly where flesh joins and hard where a limb lies on
another. The surface is found on a grid (surface nets). The colours of the vertices carry what the fur needs:
red = stripes, green = white parts, blue = length of the hair, alpha = how much the part moves with the breath."""

import math
import sys

import bpy
import mathutils
import numpy as np
from mathutils import Vector

CELL = 0.0042
LOW = np.array([-0.215, -0.235, -0.006])
HIGH = np.array([0.215, 0.205, 0.185])

HEAD = np.array([-0.020, -0.116, 0.066])
FACE = np.array([0.24, -0.93, -0.16])         # where the nose points: at whoever comes in
FACE /= np.linalg.norm(FACE)
SIDE = np.cross(FACE, [0.10, 0.0, 1.0])       # the head lies a little on its cheek
SIDE /= np.linalg.norm(SIDE)
UP = np.cross(SIDE, FACE)


def on_curl(deg, r):
    a = math.radians(deg)
    return np.array([math.cos(a) * r, math.sin(a) * r, 0.0])


def at_head(side, up, front):
    return HEAD + SIDE * side + UP * up + FACE * front


# --- distances -----------------------------------------------------------------------------------------------------------

def bone(p, a, b, ra, rb):
    """A capsule that tapers from ra to rb."""
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
    return np.linalg.norm(p - (a + t[..., None] * ab), axis=-1) - (ra + (rb - ra) * t)


def egg(p, c, axes, radii):
    q = np.stack([(p - c) @ x / r for x, r in zip(axes, radii)], axis=-1)
    n = np.linalg.norm(q, axis=-1)
    g = np.linalg.norm(q / np.array(radii), axis=-1)
    return np.where(g > 1e-6, n * (n - 1.0) / np.maximum(g, 1e-6), -min(radii))


def join(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


# angle on the curl, distance from its middle, thickness
SPINE = [(-62, 0.092, 0.060), (-35, 0.100, 0.067), (-5, 0.104, 0.069), (28, 0.104, 0.068), (62, 0.102, 0.067), (96, 0.100, 0.067),
         (130, 0.100, 0.066), (162, 0.098, 0.063), (190, 0.096, 0.057), (214, 0.096, 0.048), (232, 0.102, 0.041)]


def tail_points():
    out = []
    for i in range(20):
        t = i / 19.0
        r = 0.150 + 0.026 * math.sin(math.pi * min(t * 1.15, 1.0))
        out.append(on_curl(-48 - 118 * t, r) + np.array([0, 0, 0.021 - 0.004 * t + 0.012 * math.exp(-(t / 0.1) ** 2)]))
    return out


TAIL = tail_points()
PAWS = [((-0.082, -0.092, 0.024), (-0.018, -0.158, 0.0165)), ((-0.050, -0.088, 0.022), (0.024, -0.146, 0.0165))]
HIND = ((0.112, -0.086, 0.018), (0.052, -0.132, 0.0150))


def body(p):
    d = None
    for (a0, d0, r0), (a1, d1, r1) in zip(SPINE, SPINE[1:]):
        e = bone(p, on_curl(a0, d0) + [0, 0, r0 * 0.93], on_curl(a1, d1) + [0, 0, r1 * 0.93], r0, r1)
        d = e if d is None else np.minimum(d, e)
    # The belly inside the curl, and the thigh on top of it.
    d = join(d, egg(p, np.array([0.0, 0.018, 0.034]), np.eye(3), (0.070, 0.066, 0.044)), 0.030)
    thigh = [np.array([0.80, 0.60, 0.0]), np.array([-0.60, 0.80, 0.0]), np.array([0.0, 0.0, 1.0])]
    d = join(d, egg(p, np.array([0.070, -0.076, 0.060]), thigh, (0.062, 0.050, 0.056)), 0.012)
    d = join(d, bone(p, np.array(HIND[0]), np.array(HIND[1]), 0.021, 0.0155), 0.010)
    for a, b in PAWS:
        d = join(d, bone(p, np.array(a), np.array(b), 0.021, 0.0165), 0.008)
    return d


def tail(p):
    d = None
    for i in range(len(TAIL) - 1):
        e = bone(p, TAIL[i], TAIL[i + 1], 0.0205 - 0.0060 * i / 19.0, 0.0205 - 0.0060 * (i + 1) / 19.0)
        d = e if d is None else np.minimum(d, e)
    return d


def head(p):
    d = egg(p, at_head(0, 0.002, -0.004), (SIDE, UP, FACE), (0.0455, 0.0385, 0.0430))
    for s in (-1, 1):
        d = join(d, egg(p, at_head(0.0245 * s, -0.012, 0.014), (SIDE, UP, FACE), (0.0225, 0.0185, 0.0220)), 0.014)
        d = join(d, egg(p, at_head(0.0088 * s, -0.0135, 0.0385), (SIDE, UP, FACE), (0.0125, 0.0092, 0.0110)), 0.007)
        # The roots of the ears.
        d = join(d, egg(p, at_head(0.0275 * s, 0.028, -0.004), (SIDE, UP, FACE), (0.0145, 0.0150, 0.0110)), 0.012)
    d = join(d, bone(p, at_head(0, 0.014, 0.022), at_head(0, -0.005, 0.0445), 0.0145, 0.0072), 0.012)
    return join(d, egg(p, at_head(0, -0.0245, 0.0310), (SIDE, UP, FACE), (0.0120, 0.0080, 0.0100)), 0.008)


def cat_field(p):
    d = join(body(p), tail(p), 0.006)
    return join(d, head(p), 0.009)


# --- surface ---------------------------------------------------------------------------------------------------------------

def nets(field):
    """Naive surface nets: one vertex in every cell that the surface crosses, one square for every edge."""
    n = np.ceil((HIGH - LOW) / CELL).astype(int) + 1
    axes = [LOW[i] + CELL * np.arange(n[i]) for i in range(3)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), axis=-1)
    v = field(grid.reshape(-1, 3)).reshape(n)
    inside = v < 0.0
    total = np.zeros(tuple(n - 1) + (3,))
    hits = np.zeros(tuple(n - 1))
    corners = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    for a in corners:
        for ax in range(3):
            if a[ax]:
                continue
            b = list(a)
            b[ax] = 1
            cut = [tuple(slice(c[q], n[q] - 1 + c[q]) for q in range(3)) for c in (a, b)]
            va, vb = v[cut[0]], v[cut[1]]
            cross = (va < 0) != (vb < 0)
            t = np.where(cross, va / np.where(cross, va - vb, 1.0), 0.0)
            q = np.array(a, float)[None, None, None, :] + t[..., None] * np.eye(3)[ax]
            total += q * cross[..., None]
            hits += cross
    ids = -np.ones(tuple(n - 1), int)
    where = np.argwhere(hits > 0)
    ids[tuple(where.T)] = np.arange(len(where))
    verts = LOW + CELL * (where + total[tuple(where.T)] / hits[tuple(where.T)][:, None])
    faces = []
    for ax in range(3):
        u, w = (ax + 1) % 3, (ax + 2) % 3
        lo = [slice(None)] * 3
        hi = [slice(None)] * 3
        lo[ax], hi[ax] = slice(0, n[ax] - 1), slice(1, n[ax])
        change = inside[tuple(lo)] != inside[tuple(hi)]
        for c in np.argwhere(change):
            if c[u] == 0 or c[w] == 0 or c[u] >= n[u] - 1 or c[w] >= n[w] - 1:
                continue
            ring = []
            for du, dw in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
                q = c.copy()
                q[u] += du
                q[w] += dw
                ring.append(int(ids[tuple(q)]))
            if min(ring) >= 0:
                faces.append(ring if inside[tuple(c)] else ring[::-1])
    return verts, faces


def skin_mesh():
    verts, faces = nets(cat_field)
    mesh = bpy.data.meshes.new("Fur")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.update()
    cat = bpy.data.objects.new("Fur", mesh)
    bpy.context.collection.objects.link(cat)
    bpy.context.view_layer.objects.active = cat
    m = cat.modifiers.new("Smooth", "SMOOTH")
    m.factor = 0.5
    m.iterations = 2
    d = cat.modifiers.new("Less", "DECIMATE")
    d.ratio = min(1.0, 15000.0 / max(len(mesh.polygons) * 2, 1))
    for name in ("Smooth", "Less"):
        bpy.ops.object.modifier_apply(modifier=name)
    for v in cat.data.vertices:
        v.co.z = max(v.co.z, 0.001)
    return cat


# --- colours ---------------------------------------------------------------------------------------------------------------

def ramp(x, a, b):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def paint(cat):
    mesh = cat.data
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    p = np.array([v.co for v in mesh.vertices])
    db, dt, dh = body(p), tail(p), head(p)
    for i, q in enumerate(p):
        a = math.degrees(math.atan2(q[1], q[0]))
        around = a if a > -120 else a + 360
        r = math.hypot(q[0], q[1])
        length, white, breath = 1.0, 0.0, 0.0
        if dh[i] < min(db[i], dt[i]):
            f, s, u = (q - HEAD) @ FACE, (q - HEAD) @ SIDE, (q - HEAD) @ UP
            # Four lines on the brow, two on each cheek, white round the mouth.
            brow = max(max(0.0, 1.0 - abs(abs(s) - x) / 0.0042) for x in (0.0065, 0.0185)) * ramp(u, 0.010, 0.020)
            cheek = max(max(0.0, 1.0 - abs(u - y + (abs(s) - 0.03) * 0.35) / 0.0035) for y in (0.004, -0.010)) * ramp(abs(s), 0.026, 0.034)
            stripe = max(brow, cheek) * 0.95
            white = ramp(f, 0.024, 0.034) * ramp(-u, 0.002, 0.009) + ramp(-u, 0.020, 0.027)
            length = 0.72 - 0.44 * ramp(f, 0.010, 0.034)
        elif dt[i] < db[i]:
            t = np.argmin([np.linalg.norm(q - x) for x in TAIL]) / 19.0
            stripe = ramp(math.sin(t * 40.0), -0.1, 0.5) * 0.9
            white = ramp(t, 0.88, 0.95)
            length = 1.0
        else:
            # Ribs of a tabby, a dark line along the back, socks.
            wave = math.sin(math.radians(around) * 11.0 + 0.9 * math.sin(r * 55.0 + q[2] * 40.0))
            stripe = ramp(wave, 0.05, 0.65) * (0.35 + 0.65 * ramp(q[2], 0.02, 0.06))
            stripe = max(stripe, math.exp(-((r - 0.104) / 0.010) ** 2) * ramp(q[2], 0.105, 0.125))
            socks = min([np.linalg.norm(q - np.array(b)) for _a, b in PAWS] + [np.linalg.norm(q - np.array(HIND[1]))])
            white = ramp(-socks, -0.046, -0.030)
            white = max(white, ramp(-math.dist(q[:2], (-0.046, -0.080)), -0.052, -0.030) * ramp(-q[2], -0.060, -0.030))
            length = 1.0 - 0.55 * ramp(-socks, -0.05, -0.02)
            breath = math.exp(-((around - 80.0) / 75.0) ** 2) * ramp(q[2], 0.02, 0.08)
        layer.data[i].color = (stripe, min(white, 1.0), length, breath)


# --- face and ears -----------------------------------------------------------------------------------------------------------

def material(ob, name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    ob.data.materials.append(m)


def part(name, verts, faces, mat, color=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    material(ob, mat)
    if color:
        layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for i, v in enumerate(verts):
            layer.data[i].color = color(v)
    for f in mesh.polygons:
        f.use_smooth = True
    return ob


def ears():
    """Outside fur, inside skin. Both turn round the same root."""
    side, up, face = Vector(SIDE), Vector(UP), Vector(FACE)
    steps, around = 8, 13
    for n, s in (("L", -1), ("R", 1)):
        root = Vector(at_head(0.0265 * s, 0.026, -0.006))
        tip = up * 0.047 + side * (0.015 * s) - face * 0.002
        rows = []
        for i in range(steps):
            t = i / (steps - 1)
            wide = 0.0215 * (1 - t) ** 0.62 * (1 + 0.25 * math.sin(math.pi * t))
            bend = side * (0.004 * s * math.sin(math.pi * t))
            rows.append([tip * t + bend + side * (-math.cos(math.pi * k / (around - 1)) * wide) - face * (math.sin(math.pi * k / (around - 1)) * wide * 0.72 - 0.006) for k in range(around)])
        flat = [v for r in rows for v in r]
        quads = [(i * around + k, i * around + k + 1, (i + 1) * around + k + 1, (i + 1) * around + k) for i in range(steps - 1) for k in range(around - 1)]
        size = 0.047
        coat = part("Ear" + n, flat, quads, "fur", lambda v: (ramp(v.dot(up) / size, 0.55, 0.95) * 0.7, 0.0, 0.34, 0.0))
        lining = part("Lining" + n, [v + face * 0.0008 for v in flat], [q[::-1] for q in quads], "ear", lambda v: tuple(Vector((0.62, 0.30, 0.25)).lerp(Vector((0.78, 0.62, 0.48)), ramp(v.dot(up) / size, 0.35, 0.9))) + (1.0,))
        coat.location = root
        lining.location = root


def tube(path, radius, name, mat, sides=6, taper=False):
    verts, faces = [], []
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        x = d.cross(Vector((0.3, 0.2, 1))).normalized()
        y = d.cross(x)
        r = radius * (1.0 - 0.9 * i / (len(path) - 1)) if taper else radius
        for k in range(sides):
            t = math.tau * k / sides
            verts.append(p + (x * math.cos(t) + y * math.sin(t)) * r)
    for i in range(len(path) - 1):
        for k in range(sides):
            faces.append((i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k))
    return part(name, verts, faces, mat)


def face(cat):
    tree = mathutils.bvhtree.BVHTree.FromObject(cat, bpy.context.evaluated_depsgraph_get())
    side, up, front, middle = Vector(SIDE), Vector(UP), Vector(FACE), Vector(HEAD)

    def skin(s, u, out=0.0):
        hit, normal, _i, _d = tree.ray_cast(middle + side * s + up * u + front * 0.060, -front)
        return (hit if hit else middle + front * 0.05) + (normal if normal else front) * out

    for n, s in (("LidL", -1), ("LidR", 1)):
        # Shut eyes: a bow that hangs, thicker in the middle than at its ends.
        path = [skin(s * (0.0125 + 0.0165 * t), 0.0050 - 0.0062 * math.sin(math.pi * t) + 0.0045 * t, 0.0034) for t in [i / 10 for i in range(11)]]
        tube(path, 0.00155, n, "line")
    nose = skin(0, -0.0068, 0.0016)
    v = [nose + side * 0.0056 + up * 0.0030, nose - side * 0.0056 + up * 0.0030, nose - up * 0.0044, nose + front * 0.0036 + up * 0.0008]
    part("Nose", v, [(0, 3, 2), (1, 2, 3), (0, 1, 3), (0, 2, 1)], "nose")
    for n, s in (("LipL", -1), ("LipR", 1)):
        path = [skin(s * 0.0115 * t, -0.0125 - 0.0062 * math.sin(math.pi * 0.62 * t), 0.0022) for t in [i / 6 for i in range(7)]]
        tube(path, 0.00095, n, "line")
        for w in range(4):
            root = skin(s * (0.013 + 0.001 * w), -0.0115 - 0.0026 * (w - 1.5), 0.0)
            way = (side * s + front * (0.30 - 0.12 * w) + up * (0.12 - 0.11 * w)).normalized()
            tube([root + way * 0.056 * t - Vector((0, 0, 0.012 * t * t)) for t in [i / 6 for i in range(7)]], 0.00036, "%sHair%d" % (n, w), "whisker", 4, True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    cat = skin_mesh()
    paint(cat)
    material(cat, "fur")
    for f in cat.data.polygons:
        f.use_smooth = True
    ears()
    face(cat)
    print("triangles", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"))
    bpy.ops.export_scene.gltf(filepath=sys.argv[-1], export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=True, export_active_vertex_color_when_no_material=True, export_animations=False)


main()
