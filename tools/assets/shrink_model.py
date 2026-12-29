"""bpy: load one glTF, decimate to a triangle budget, resize textures, save .gltf + .webp."""
import os, sys
import bpy
src, dst, budget, px = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
def tris(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)
total = sum(tris(o) for o in meshes)
if total > budget * 1.1:
    ratio = budget / total
    for o in meshes:
        bpy.context.view_layer.objects.active = o
        m = o.modifiers.new("dec", "DECIMATE")
        m.ratio = max(ratio, 24 / max(tris(o), 1)) if tris(o) else 1
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
for im in bpy.data.images:
    if im.size[0] > px or im.size[1] > px:
        k = px / max(im.size)
        im.scale(max(1, int(im.size[0] * k)), max(1, int(im.size[1] * k)))
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLTF_SEPARATE", export_image_format="WEBP", export_image_quality=84, export_animations=False, export_apply=False)
d = os.path.dirname(dst)
print(os.path.basename(dst), total, "->", sum(tris(o) for o in meshes), "tris", sum(os.path.getsize(os.path.join(d, f)) for f in os.listdir(d)) // 1024, "KiB")
