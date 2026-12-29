"""Make exported glTF files load cleanly in Godot: no dangling textures, and glass that is see-through.

Godot has no KHR_materials_transmission, so transmissive materials get a low alpha instead.
"""
import json, sys

def tidy(path):
    d = json.load(open(path))
    for m in d.get("materials", []):
        ext = m.pop("extensions", {})
        if "KHR_materials_transmission" in ext:
            m["alphaMode"] = "BLEND"
            pbr = m.setdefault("pbrMetallicRoughness", {})
            c = pbr.get("baseColorFactor", [1, 1, 1, 1])
            pbr["baseColorFactor"] = c[:3] + [min(c[3], 0.22)]
    for t in d.get("textures", []):
        if "source" not in t and "EXT_texture_webp" not in t.get("extensions", {}):
            t["extensions"] = {"EXT_texture_webp": {"source": 0}}
    d["extensionsUsed"] = [e for e in d.get("extensionsUsed", []) if not e.startswith("KHR_materials")]
    if not d["extensionsUsed"]:
        del d["extensionsUsed"]
    json.dump(d, open(path, "w"), separators=(",", ":"))

for p in sys.argv[1:]:
    tidy(p)
