#!/usr/bin/env python3
"""Fetch CC0 models and materials from Poly Haven and shrink them for the game.

    fetch_polyhaven.py props|materials|hdri --cache DIR --out DIR [--only id,...]

Needs `pip install bpy pillow` for props. Every download is checked against the
md5 that the Poly Haven API publishes. Output is .gltf + .bin + .webp, with
Godot .import sidecars for the textures so they load GPU compressed.
"""
import argparse, concurrent.futures as cf, hashlib, json, os, subprocess, sys, urllib.request
HERE = os.path.dirname(os.path.abspath(__file__))
UA = {"User-Agent": "asset-fetcher/1.0"}

def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=90) as r:
        return r.read()

def fetch(url, md5, dst):
    if os.path.exists(dst) and hashlib.md5(open(dst, "rb").read()).hexdigest() == md5:
        return dst
    data = get(url)
    if hashlib.md5(data).hexdigest() != md5:
        raise RuntimeError("md5 mismatch for " + url)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with open(dst, "wb") as f:
        f.write(data)
    return dst

def files(asset, cache):
    p = os.path.join(cache, "api", asset + ".json")
    if not os.path.exists(p):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(get("https://api.polyhaven.com/files/" + asset))
    return json.load(open(p))

def rows(name):
    for l in open(os.path.join(HERE, name)):
        l = l.split("#")[0].split()
        if l:
            yield l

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
detect_3d/compress_to=0
"""

def sidecar(path, normal):
    res = path.replace(os.sep, "/").split("/game/", 1)[-1]
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w") as f:
            f.write(IMPORT.format(res=res, normal=1 if normal else 2))

def one_prop(row, cache, out):
    aid, tris, px = row[0], int(row[1]), int(row[2])
    dst = os.path.join(out, aid.lower())
    if os.path.exists(os.path.join(dst, aid.lower() + ".gltf")):
        return aid + " kept"
    f = files(aid, cache)["gltf"]
    res = "2k" if px > 1024 and "2k" in f else "1k"
    g = f[res]["gltf"]
    src = os.path.join(cache, "models", aid)
    main = fetch(g["url"], g["md5"], os.path.join(src, os.path.basename(g["url"])))
    for rel, inc in g["include"].items():
        fetch(inc["url"], inc["md5"], os.path.join(src, rel))
    os.makedirs(dst, exist_ok=True)
    r = subprocess.run([sys.executable, "-I", os.path.join(HERE, "shrink_model.py"), main, os.path.join(dst, aid.lower() + ".gltf"), str(tris), str(px)], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(aid + ": " + (r.stderr or r.stdout)[-600:])
    subprocess.run([sys.executable, "-I", os.path.join(HERE, "tidy_gltf.py"), os.path.join(dst, aid.lower() + ".gltf")], check=True)
    for t in os.listdir(dst):
        if t.endswith(".webp"):
            sidecar(os.path.join(dst, t), "nor" in t.lower())
    return r.stdout.strip().splitlines()[-1]

def one_material(row, cache, out):
    from PIL import Image
    aid, px = row[0], int(row[1])
    f = files(aid, cache)
    dst = os.path.join(out, aid)
    os.makedirs(dst, exist_ok=True)
    res = "2k" if px > 1024 else "1k"
    for key, name in (("Diffuse", "diff"), ("nor_gl", "nor"), ("arm", "arm"), ("Displacement", "disp")):
        if key not in f or name == "disp" and "disp" not in row[2:]:     # heights are for floors with puddles
            continue
        o = os.path.join(dst, name + ".webp")
        if not os.path.exists(o):
            j = f[key][res]["jpg"]
            p = fetch(j["url"], j["md5"], os.path.join(cache, "tex", aid, name + ".jpg"))
            im = Image.open(p).convert("RGB")
            size = px if name != "disp" else min(px, 512)
            if im.size[0] != size:
                im = im.resize((size, size), Image.LANCZOS)
            im.save(o, "WEBP", quality=88 if name == "nor" else 82)
        sidecar(o, name == "nor")
    return aid

def one_hdri(row, cache, out):
    aid = row[0]
    j = files(aid, cache)["hdri"]["2k"]["hdr"]
    os.makedirs(out, exist_ok=True)
    fetch(j["url"], j["md5"], os.path.join(out, aid + ".hdr"))
    return aid

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("kind", choices=["props", "materials", "hdri"])
    ap.add_argument("--cache", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", default="")
    ap.add_argument("--jobs", type=int, default=3)
    a = ap.parse_args()
    fn = {"props": one_prop, "materials": one_material, "hdri": one_hdri}[a.kind]
    todo = [r for r in rows(a.kind + ".txt") if not a.only or r[0] in a.only.split(",")]
    bad = 0
    with cf.ThreadPoolExecutor(a.jobs) as ex:
        futs = {ex.submit(fn, r, os.path.abspath(a.cache), os.path.abspath(a.out)): r[0] for r in todo}
        for fu in cf.as_completed(futs):
            try:
                print("ok  ", fu.result(), flush=True)
            except Exception as e:
                bad += 1
                print("FAIL", futs[fu], e, flush=True)
    sys.exit(1 if bad else 0)
