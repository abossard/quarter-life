"""Mesh helpers for models.py. Everything is written in the game's axes: metres, Y up, -Z forward."""
import bpy, bmesh, math, random
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

MATS = {}

def mat(name):
    if name not in MATS:
        MATS[name] = bpy.data.materials.new(name)
    return MATS[name]

def V(x, y, z):
    return Vector((x, -z, y))     # game to Blender

def rot(x=0, y=0, z=0):
    """Rotation in degrees about the game's axes, X first."""
    r = Matrix.Rotation(math.radians(y), 4, 'Z') @ Matrix.Rotation(math.radians(x), 4, 'X')
    return Matrix.Rotation(math.radians(-z), 4, 'Y') @ r if z and not (x or y) else r @ Matrix.Rotation(math.radians(-z), 4, 'Y')

class Model:
    def __init__(self, name):
        self.name = name
        self.nodes = {}       # node -> (origin, [objects])
        self.origins = {}
        self.node("Body")

    def node(self, name, origin=(0, 0, 0)):
        self.now = name
        self.nodes.setdefault(name, [])
        self.origins.setdefault(name, V(*origin))
        return self

    def add(self, bm, material, bevel=0.0, seg=2, smooth=35, at=(0, 0, 0), turn=None, rub=True):
        """Adds a mesh to the current node. `at` and `turn` place it relative to the model."""
        me = bpy.data.meshes.new("part")
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if any(e.is_boundary for e in bm.edges):                 # an open shell has no inside: face it outwards
            mid = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
            if sum(f.normal.dot(f.calc_center_median() - mid) * f.calc_area() for f in bm.faces) < 0:
                bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(me); bm.free()
        me.materials.append(mat(material))
        me.materials.append(mat("_edge"))
        ob = bpy.data.objects.new("part", me)
        bpy.context.scene.collection.objects.link(ob)
        ob.matrix_world = Matrix.Translation(V(*at)) @ (turn or Matrix.Identity(4))
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(smooth))
        if bevel > 0:
            m = ob.modifiers.new("bevel", "BEVEL")
            m.width = bevel; m.segments = seg; m.limit_method = 'ANGLE'; m.angle_limit = math.radians(30)
            m.harden_normals = True; m.material = 1 if rub else -1
        self.nodes[self.now].append(ob)
        return ob

    # --- primitives ---
    def box(self, size, at, material, bevel=0.003, seg=2, turn=None, taper=1.0, rub=True):
        bm = bmesh.new()
        x, y, z = size[0] / 2, size[1] / 2, size[2] / 2
        vs = []
        for sy in (-1, 1):
            k = taper if sy > 0 else 1.0
            for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                vs.append(bm.verts.new(V(sx * x * k, sy * y, sz * z * k)))
        bm.faces.new(vs[0:4]); bm.faces.new(vs[4:8])
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((vs[i], vs[j], vs[4 + j], vs[4 + i]))
        return self.add(bm, material, bevel, seg, at=at, turn=turn, rub=rub)

    def lathe(self, profile, at, material, axis='y', seg=32, smooth=35, turn=None, arc=360, bevel=0.0):
        """profile: [(radius, height)] around `axis`."""
        bm = bmesh.new()
        rings = []
        full = arc == 360
        count = seg if full else seg + 1
        for r, h in profile:
            ring = []
            for i in range(count):
                a = math.radians(arc) * i / seg
                p = (r * math.cos(a), h, r * math.sin(a))
                if axis == 'z': p = (p[0], p[2], p[1])
                if axis == 'x': p = (p[1], p[0], p[2])
                ring.append(bm.verts.new(V(*p)) if r > 1e-6 or not ring else ring[0])
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                j = (i + 1) % count
                face = []
                for v in (a[i], a[j], b[j], b[i]):
                    if v not in face: face.append(v)
                if len(face) > 2: bm.faces.new(face)
        return self.add(bm, material, bevel, 2, smooth, at, turn)

    def cyl(self, r, h, at, material, axis='y', seg=24, bevel=0.002, r2=None, turn=None):
        r2 = r if r2 is None else r2
        b = min(bevel, r * 0.4, h * 0.4)
        prof = [(0, -h / 2), (r - b, -h / 2), (r, -h / 2 + b), (r2, h / 2 - b), (r2 - b, h / 2), (0, h / 2)] if b > 0 else \
               [(0, -h / 2), (r, -h / 2), (r2, h / 2), (0, h / 2)]
        return self.lathe(prof, at, material, axis, seg, 50 if b > 0 else 35, turn)

    def tube(self, points, r, material, seg=8, closed=False, squash=1.0, at=(0, 0, 0), turn=None, radii=None):
        pts = [Vector(p) for p in points]
        bm = bmesh.new()
        rings = []
        up = None
        n = len(pts)
        for i, p in enumerate(pts):
            a = pts[(i - 1) % n] if closed or i > 0 else p
            b = pts[(i + 1) % n] if closed or i < n - 1 else p
            t = (b - a).normalized()
            if up is None:
                up = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
            side = t.cross(up).normalized()
            up = side.cross(t).normalized()
            rr = radii[i] if radii else r
            rings.append([bm.verts.new(V(*(p + side * rr * math.cos(k) + up * rr * squash * math.sin(k))))
                          for k in (2 * math.pi * j / seg for j in range(seg))])
        pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
        for a, b in pairs:
            for j in range(seg):
                bm.faces.new((a[j], a[(j + 1) % seg], b[(j + 1) % seg], b[j]))
        if not closed:
            bm.faces.new(rings[0]); bm.faces.new(rings[-1])
        return self.add(bm, material, smooth=50, at=at, turn=turn)

    def torus(self, R, r, at, material, axis='y', seg=32, ring=8, turn=None):
        pts = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            p = (R * math.cos(a), 0, R * math.sin(a))
            if axis == 'z': p = (p[0], p[2], 0)
            if axis == 'x': p = (0, p[0], p[2])
            pts.append(p)
        return self.tube(pts, r, material, ring, True, at=at, turn=turn)

    def loft(self, rings, material, corner=6, smooth=32, caps=(True, True), at=(0, 0, 0), turn=None, bevel=0.0, loop=False):
        """loop joins the last ring to the first, for a frame with a hole. rings: [(z, width, height, corner radius, centre x, centre y)]: rounded rectangles along Z."""
        bm = bmesh.new()
        made = [[bm.verts.new(V(x, y, z)) for x, y in rounded(w, h, c, corner, cx, cy)] for z, w, h, c, cx, cy in rings]
        n = len(made[0])
        for a, b in list(zip(made, made[1:])) + ([(made[-1], made[0])] if loop else []):
            for i in range(n):
                bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
        if caps[0]: bm.faces.new(made[0])
        if caps[1]: bm.faces.new(made[-1])
        return self.add(bm, material, bevel, 2, smooth, at, turn)

    def extrude(self, outline, depth, material, axis='x', bevel=0.003, seg=2, at=(0, 0, 0), turn=None, holes=(), shape=None):
        """outline: [(a, b)], pushed `depth` along `axis`, centred. For x: (z, y). For y: (x, z). For z: (x, y)."""
        bm = bmesh.new()
        def put(a, b, d):
            p = {'x': (d, b, a), 'y': (a, d, b), 'z': (a, b, d)}[axis]
            if shape: p = shape(*p)
            return bm.verts.new(V(*p))
        ends = []
        for d in (-depth / 2, depth / 2):
            loops = [[put(a, b, d) for a, b in loop] for loop in (outline, *holes)]
            if holes:
                edges = [bm.edges.new((l[i], l[(i + 1) % len(l)])) for l in loops for i in range(len(l))]
                bmesh.ops.triangle_fill(bm, use_beauty=True, edges=edges)
            else:
                bm.faces.new(loops[0])
            ends.append(loops)
        for la, lb in zip(*ends):
            for i in range(len(la)):
                j = (i + 1) % len(la)
                bm.faces.new((la[i], la[j], lb[j], lb[i]))
        return self.add(bm, material, bevel, seg, at=at, turn=turn)

    def screw(self, at, r=0.004, material="steel", axis='z', sign=1):
        off = {'x': (sign, 0, 0), 'y': (0, sign, 0), 'z': (0, 0, sign)}[axis]
        prof = [(r, 0), (r, r * 0.35 * sign), (r * 0.7, r * 0.7 * sign), (0, r * 0.8 * sign)]
        return self.lathe(prof, at, material, axis, 10, 50)

    # --- output ---
    def bake(self, ao_dist, rays=40):
        """Joins the parts of each node and paints occlusion and rubbed edges into the vertex colours."""
        joined = {}
        for name, obs in self.nodes.items():
            if not obs: continue
            dg = bpy.context.evaluated_depsgraph_get()
            bm = bmesh.new()
            slots, index = [], {}
            for ob in obs:
                ev = ob.evaluated_get(dg)
                me = ev.to_mesh()
                me.transform(ob.matrix_world)
                real = ob.data.materials[0].name
                if real not in index:
                    index[real] = len(slots); slots.append(real)
                part = bmesh.new(); part.from_mesh(me)
                rubbed = part.faces.layers.int.new("rub")
                for f in part.faces:
                    f[rubbed] = 1 if f.material_index == 1 else 0
                    f.material_index = index[real]
                tmp = bpy.data.meshes.new("tmp"); part.to_mesh(tmp); part.free()
                bm.from_mesh(tmp); bpy.data.meshes.remove(tmp)
                ev.to_mesh_clear()
            me = bpy.data.meshes.new(name)
            bm.to_mesh(me); bm.free()
            for s in slots: me.materials.append(mat(s))
            joined[name] = me
        verts, polys = [], []
        for me in joined.values():
            base = len(verts)
            verts += [v.co.copy() for v in me.vertices]
            polys += [[base + i for i in p.vertices] for p in me.polygons]
        tree = BVHTree.FromPolygons(verts, polys)
        random.seed(4)
        dirs = []
        for i in range(rays):
            z = 1 - 2 * (i + 0.5) / rays; a = i * 2.39996
            q = math.sqrt(1 - z * z); dirs.append(Vector((q * math.cos(a), q * math.sin(a), z)))
        for me in joined.values():
            light = []
            for v in me.vertices:
                hit = total = 0.0
                o = v.co + v.normal * 0.0015
                for d in dirs:
                    c = d.dot(v.normal)
                    if c <= 0.05: continue
                    total += c
                    h = tree.ray_cast(o, d, ao_dist)
                    if h[0] is not None: hit += c * (1 - h[3] / ao_dist) ** 0.5
                light.append(1 - hit / max(total, 1e-6))
            col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
            rub = me.attributes["rub"].data
            for p in me.polygons:
                g = float(rub[p.index].value)
                for li in p.loop_indices:
                    col.data[li].color = (light[me.loops[li].vertex_index], g, 0, 1)
            me.attributes.remove(me.attributes["rub"])
            me.color_attributes.active_color = me.color_attributes["Col"]
        return joined

    def export(self, folder, ao=0.12):
        joined = self.bake(ao)
        for ob in list(bpy.context.scene.collection.objects):
            bpy.data.objects.remove(ob)
        root = bpy.data.objects.new(self.name, None)
        bpy.context.scene.collection.objects.link(root)
        tris = 0
        for name, me in joined.items():
            o = self.origins[name]
            me.transform(Matrix.Translation(-o))
            ob = bpy.data.objects.new(name, me)
            ob.location = o; ob.parent = root
            bpy.context.scene.collection.objects.link(ob)
            me.calc_loop_triangles(); tris += len(me.loop_triangles)
        bpy.ops.export_scene.gltf(filepath=f"{folder}/{self.name}.glb", export_format='GLB', export_vertex_color='ACTIVE',
                                  export_all_vertex_colors=False, export_yup=True, export_animations=False, export_materials='EXPORT',
                                  export_texcoords=False, export_normals=True)
        print("MODEL", self.name, "tris", tris, "nodes", list(joined))
        for ob in list(bpy.context.scene.collection.objects):
            bpy.data.objects.remove(ob)

def rounded(w, h, c, n, cx=0.0, cy=0.0):
    c = min(c, w / 2 - 1e-4, h / 2 - 1e-4)
    out = []
    for qx, qy, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for i in range(n + 1):
            a = math.radians(start + 90 * i / n)
            out.append((cx + qx * (w / 2 - c) + c * math.cos(a), cy + qy * (h / 2 - c) + c * math.sin(a)))
    return out

def circle(r, n=24, cx=0.0, cy=0.0, start=0.0):
    return [(cx + r * math.cos(start + 2 * math.pi * i / n), cy + r * math.sin(start + 2 * math.pi * i / n)) for i in range(n)]

def gear(r, teeth, depth):
    out = []
    for i in range(teeth):
        for k, rr in ((0.0, r - depth), (0.22, r - depth), (0.32, r), (0.68, r), (0.78, r - depth)):
            a = 2 * math.pi * (i + k) / teeth
            out.append((rr * math.cos(a), rr * math.sin(a)))
    return out

def arc_points(r, a0, a1, n, centre=(0, 0, 0), plane='yz'):
    out = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        c, s = r * math.cos(a), r * math.sin(a)
        p = {'yz': (0, s, c), 'xy': (c, s, 0), 'xz': (c, 0, s)}[plane]
        out.append(tuple(centre[k] + p[k] for k in range(3)))
    return out
