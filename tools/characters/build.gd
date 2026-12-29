extends SceneTree
## Turns Microsoft Rocketbox avatars and animations (MIT) into the game's cast.
##
##   godot --headless --path tools/characters --script build.gd -- --src=DIR --out=GAME/characters [--only=avatars,clips] [--id=medical_male_01]
##
## DIR holds the "Assets" folder that fetch.sh fills. Writes:
##   avatars/<id>/<id>.scn      Skeleton3D with two meshes: Body, and Face with the blend shapes the game uses.
##                              Metadata: eye_uv, and wear with a lanyard, an armband and the shape of the head (fit.gd)
##   anim/m.res, anim/f.res     AnimationLibrary with compressed tracks for the 53 bones below the face
## Textures come from textures.py. Clips and avatars do not share a rest pose, so tracks hold absolute local rotations.

const Fit := preload("fit.gd")
const LIPS: Array[String] = ["sil", "pp", "ff", "th", "dd", "kk", "ch", "ss", "nn", "rr", "aa", "e", "i", "o", "u"]
## Shapes of the game made of ARKit shapes of the avatar.
const FACE := {
	"brow_down": ["AK_01", "AK_02"], "brow_inner": ["AK_03"], "brow_outer_l": ["AK_04"], "brow_outer_r": ["AK_05"],
	"cheek": ["AK_07", "AK_08"], "blink_l": ["AK_09"], "blink_r": ["AK_10"], "squint": ["AK_19", "AK_20"], "wide": ["AK_21", "AK_22"],
	"jaw": ["AK_25"], "smile_l": ["AK_44"], "smile_r": ["AK_45"], "frown": ["AK_30", "AK_31"], "press": ["AK_36", "AK_37"],
	"pucker": ["AK_38"], "sneer": ["AK_50", "AK_51"],
}
const FPS := 30.0
## Weapons do not belong in this keep.
const LEAVE_OUT: Array[String] = ["pistol"]
## Between the eyes and between the ears, as in cast.gd.
const EYES := {"m": Vector3(0, 1.686, 0.094), "f": Vector3(0, 1.612, 0.029)}
const EARS := {"m": Vector3(0, 1.664, 0.0), "f": Vector3(0, 1.590, -0.049)}
## What build=1 adds, as a share of the distance from the middle of a limb: to the sides, and to front and back.
const FULLER := {"Pelvis": Vector2(0.20, 0.22), "Spine": Vector2(0.22, 0.34), "Spine1": Vector2(0.17, 0.30), "Spine2": Vector2(0.09, 0.15), "Neck": Vector2(0.10, 0.10),
	"Thigh": Vector2(0.16, 0.16), "Calf": Vector2(0.12, 0.12), "UpperArm": Vector2(0.20, 0.20), "Forearm": Vector2(0.10, 0.10), "Clavicle": Vector2(0.03, 0.06), "Head": Vector2(0.05, 0.03)}

var _args := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var only: String = _args.get("only", "avatars,clips")
	if "avatars" in only:
		_avatars()
	if "clips" in only:
		_clips("m", "f")
		_clips("f", "m")
	quit()

func _load(path: String) -> Node:
	var doc := FBXDocument.new()
	var state := FBXState.new()
	if doc.append_from_file(path, state) != OK:
		printerr("cannot read ", path)
		return null
	return doc.generate_scene(state, FPS)

func _rows(file: String, comment: String) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	for line in FileAccess.get_file_as_string("res://" + file).split("\n"):
		var words := line.get_slice(comment, 0).split(" ", false)
		if words.size() > 0:
			out.append(words)
	return out

static func _is_face(bone: String) -> bool:
	return bone.begins_with("Bip01 ") and not bone.begins_with("Bip01 L ") and not bone.begins_with("Bip01 R ") \
		and bone not in ["Bip01 Pelvis", "Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck", "Bip01 Head"]

# ---------------------------------------------------------------- avatars

func _avatars() -> void:
	for row in _rows("cast.txt", "//"):
		var id := row[1].to_lower()
		if _args.has("id") and not id in (_args["id"] as String).split(","):
			continue
		var fuller := 0.0
		var hair_from := INF
		for word in row.slice(2):
			if word.begins_with("build="):
				fuller = word.trim_prefix("build=").to_float()
			elif word.begins_with("hair_from="):
				hair_from = word.trim_prefix("hair_from=").to_float()
		var scene := _load("%s/Assets/Avatars/%s/%s/Export/%s_facial.fbx" % [_args["src"], row[0], row[1], row[1]])
		if scene == null:
			continue
		var from: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
		var source: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var skeleton := Skeleton3D.new()
		skeleton.name = "Skeleton3D"
		for b in from.get_bone_count():
			skeleton.add_bone(from.get_bone_name(b))
			skeleton.set_bone_parent(b, from.get_bone_parent(b))
			skeleton.set_bone_rest(b, from.get_bone_rest(b))
		skeleton.reset_bone_poses()
		var body := ImporterMesh.new()
		var face := ImporterMesh.new()
		for shape in _shape_names():
			face.add_blend_shape(shape)
		var mesh: ArrayMesh = source.mesh
		var fit := Fit.new(from, source.skin)
		var tris := 0
		for s in mesh.get_surface_count():
			var part := mesh.surface_get_name(s).get_slice("_", mesh.surface_get_name(s).get_slice_count("_") - 1).to_lower()
			if part in LEAVE_OUT:
				continue
			var arrays := mesh.surface_get_arrays(s)
			tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			var shapes := _shapes(mesh, s, arrays)
			_fill_out(arrays, shapes, fuller, source.skin, from)
			if part != "glasses":
				fit.add(arrays, INF if part == "body" else hair_from)
			if shapes.is_empty():
				body.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, part)
			else:
				face.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, null, part)
		for m: Array in [["Body", body], ["Face", face]]:
			var im: ImporterMesh = m[1]
			im.generate_lods(25.0, 60.0, [])
			var mi := MeshInstance3D.new()
			mi.name = m[0]
			mi.mesh = im.get_mesh()
			mi.skin = source.skin
			mi.skeleton = NodePath("..")
			skeleton.add_child(mi)
			mi.owner = skeleton
		skeleton.set_meta("eye_uv", _eye_uv(mesh, source.skin, from))
		var gender := "f" if "female" in id else "m"
		skeleton.set_meta("wear", fit.result(EYES[gender], EARS[gender]))
		var packed := PackedScene.new()
		packed.pack(skeleton)
		var dir: String = _args["out"].path_join("avatars").path_join(id)
		DirAccess.make_dir_recursive_absolute(dir)
		ResourceSaver.save(packed, dir.path_join(id + ".scn"), ResourceSaver.FLAG_COMPRESS)
		var eye := from.get_bone_global_rest(from.find_bone("Bip01 REye")).origin
		print("%-24s %5d tris  body %s  face %s  eyes %.3f %s" % [id, tris, _names(skeleton.get_node("Body")), _names(skeleton.get_node("Face")), eye.y, skeleton.get_meta("eye_uv")])
		scene.free()
		skeleton.free()

## A fuller or a slighter figure than the one that the library uses for everybody. Muscles and cloth move out from the
## middle of the limb that they hang on.
func _fill_out(arrays: Array, shapes: Array[Array], much: float, skin: Skin, sk: Skeleton3D) -> void:
	if much == 0.0:
		return
	var limbs := {}      # bind -> [middle, direction, share]
	for i in skin.get_bind_count():
		var bone := String(skin.get_bind_name(i))
		if bone == "":
			bone = sk.get_bone_name(skin.get_bind_bone(i))
		var kind := bone.get_slice(" ", bone.get_slice_count(" ") - 1)
		if _is_face(bone):
			kind = "Head"
		if not FULLER.has(kind):
			continue
		var at := sk.get_bone_global_rest(sk.find_bone(bone if kind != "Head" else "Bip01 Head")).origin
		var next: Dictionary = {"Thigh": "Calf", "Calf": "Foot", "UpperArm": "Forearm", "Forearm": "Hand"}
		var way := Vector3.UP
		if next.has(kind):
			way = (sk.get_bone_global_rest(sk.find_bone(bone.replace(kind, next[kind]))).origin - at).normalized()
		limbs[i] = [at, way, FULLER[kind]]
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / v.size()
	var stand := Fit.upright(sk, skin)
	for i in v.size():
		var move := Vector3.ZERO
		var p := stand * v[i]
		for k in per:
			var w := weights[i * per + k]
			if w > 0.0 and limbs.has(bones[i * per + k]):
				var limb: Array = limbs[bones[i * per + k]]
				var out: Vector3 = p - limb[0]
				out -= (limb[1] as Vector3) * out.dot(limb[1])
				# Cheeks and chin, not the skull.
				var share := w * (1.0 - smoothstep(-0.02, 0.07, p.y - (limb[0] as Vector3).y) if limb[2] == FULLER["Head"] else 1.0)
				move += Vector3(out.x * limb[2].x, out.y * limb[2].x, out.z * limb[2].y) * share
		move = stand.basis.inverse() * move * much
		v[i] += move
		for shape in shapes:
			shape[Mesh.ARRAY_VERTEX][i] += move
	arrays[Mesh.ARRAY_VERTEX] = v

## Where the eyeballs are in the head texture: they get their own gloss in the shader.
func _eye_uv(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D) -> Rect2:
	var found := PackedVector2Array()
	for s in mesh.get_surface_count():
		if not mesh.surface_get_name(s).to_lower().ends_with("head"):
			continue
		var a := mesh.surface_get_arrays(s)
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / uv.size()
		for i in uv.size():
			for k in per:
				if weights[i * per + k] > 0.95:
					var bind := bones[i * per + k]
					var bone := String(skin.get_bind_name(bind))
					if bone == "":
						bone = sk.get_bone_name(skin.get_bind_bone(bind))
					if bone in ["Bip01 REye", "Bip01 LEye"]:
						found.append(uv[i])
	# Some avatars have a stray vertex on these bones, so take what lies about the middle one.
	var sorted := Array(found)
	sorted.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x + x.y < y.x + y.y)
	var middle: Vector2 = sorted[sorted.size() / 2]
	var rect := Rect2(middle, Vector2.ZERO)
	for p in found:
		if p.distance_to(middle) < 0.12:
			rect = rect.expand(p)
	return rect

func _names(mi: MeshInstance3D) -> String:
	var out := PackedStringArray()
	for s in mi.mesh.get_surface_count():
		out.append((mi.mesh as ArrayMesh).surface_get_name(s))
	return ",".join(out)

func _shape_names() -> PackedStringArray:
	var out := PackedStringArray()
	for l in LIPS:
		out.append("vi_" + l)
	for f: String in FACE:
		out.append(f)
	return out

## The blend shapes of one surface, or [] when none of them moves it.
func _shapes(mesh: ArrayMesh, surface: int, base: Array) -> Array[Array]:
	var all := mesh.surface_get_blend_shape_arrays(surface)
	var index := {}
	for i in mesh.get_blend_shape_count():
		index[String(mesh.get_blend_shape_name(i)).get_slice(".", 1).left(8 if "AA_VI" in mesh.get_blend_shape_name(i) else 5)] = i
	var out: Array[Array] = []
	var moved := 0.0
	var recipes: Array[Array] = []
	for i in LIPS.size():
		recipes.append(["AA_VI_%02d" % i])
	for f: String in FACE:
		recipes.append(FACE[f])
	var v0: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var n0: PackedVector3Array = base[Mesh.ARRAY_NORMAL]
	var t0: PackedFloat32Array = base[Mesh.ARRAY_TANGENT]
	for recipe in recipes:
		var v := v0.duplicate()
		var n := n0.duplicate()
		for key: String in recipe:
			if not index.has(key):
				printerr("no shape ", key)
				continue
			var a: Array = all[index[key]]
			var va: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var na: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			for i in v.size():
				var d := va[i] - v0[i]
				if d.length_squared() > 1e-10:
					v[i] += d
					n[i] += na[i] - n0[i]
					moved = maxf(moved, d.length())
		for i in n.size():
			n[i] = n[i].normalized() if n[i].length_squared() > 1e-6 else n0[i]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TANGENT] = t0
		out.append(arrays)
	return out if moved > 0.0002 else ([] as Array[Array])

# ---------------------------------------------------------------- clips

func _clips(gender: String, other: String) -> void:
	var library := AnimationLibrary.new()
	for row in _rows("clips.txt", "#"):
		var path := ""
		var mirrored := row[1].begins_with("mirror:")
		row[1] = row[1].trim_prefix("mirror:")
		for name in row[1].split("|"):
			path = _clip_path(gender + "_" + name)
			if path != "":
				break
		if path == "":
			path = _clip_path(other + "_" + row[1].get_slice("|", 0))
		if path == "":
			printerr("no clip for ", row[0])
			continue
		var clip := _convert(path, row[2], mirrored)
		library.add_animation(row[0], clip)
	var file: String = _args["out"].path_join("anim").path_join(gender + ".res")
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	ResourceSaver.save(library, file, ResourceSaver.FLAG_COMPRESS)
	print(file, "  ", library.get_animation_list().size(), " clips  ", FileAccess.get_size(file) / 1024, " KB")

func _clip_path(name: String) -> String:
	for kind: String in ["static", "xy", "xyz"]:
		var p := "%s/Assets/Animations/all_animations_max_motextr_%s/%s.max.fbx" % [_args["src"], kind, name]
		if FileAccess.file_exists(p):
			return p
	return ""

func _convert(path: String, root_mode: String, mirrored := false) -> Animation:
	var scene := _load(path)
	var from: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var a := player.get_animation(player.get_animation_list()[0])
	var frames := int(round(a.length * FPS)) + 1
	var out := Animation.new()
	out.length = (frames - 1) / FPS
	out.step = 1.0 / FPS
	if mirrored:
		_mirror(a, from, frames)
	var root := _root_motion(a, frames, root_mode)
	for b in from.get_bone_count():
		var bone := from.get_bone_name(b)
		if _is_face(bone) or bone.ends_with("Nub"):
			continue
		var src := a.find_track("Skeleton3D:" + bone, Animation.TYPE_ROTATION_3D)
		var keys: Array[Quaternion] = []
		for i in frames:
			var q := a.rotation_track_interpolate(src, i / FPS) if src >= 0 else from.get_bone_rest(b).basis.get_rotation_quaternion()
			if bone == "Bip01":
				q = Quaternion(Vector3.UP, -(root[i] as Vector3).z) * q
			keys.append(q.normalized())
		_add_rotation(out, bone, keys)
		if bone == "Bip01":
			var p := a.find_track("Skeleton3D:Bip01", Animation.TYPE_POSITION_3D)
			var t := out.add_track(Animation.TYPE_POSITION_3D)
			out.track_set_path(t, "Skeleton3D:Bip01")
			for i in frames:
				var pos := a.position_track_interpolate(p, i / FPS) if p >= 0 else from.get_bone_rest(b).origin
				out.position_track_insert_key(t, i / FPS, pos - Vector3(root[i].x, 0, root[i].y))
	if root_mode == "walk":
		out.set_meta("speed", (root[frames - 1] as Vector3).y / out.length)
	elif root_mode == "move":
		out.set_meta("root", PackedVector3Array(root))
	if root_mode != "move":
		out.loop_mode = Animation.LOOP_LINEAR
	out.optimize(0.004, 0.004, 3)
	out.compress()
	scene.free()
	return out

## Reflects a clip at the plane x = 0. The rest pose is symmetric, which gives the axes of the bones of the other side.
func _mirror(a: Animation, sk: Skeleton3D, frames: int) -> void:
	var count := sk.get_bone_count()
	var other := PackedInt32Array()
	var fix: Array[Quaternion] = []
	var rest: Array[Quaternion] = []
	for b in count:
		var name := sk.get_bone_name(b)
		var twin := name.replace(" L ", " # ").replace(" R ", " L ").replace(" # ", " R ")
		other.append(sk.find_bone(twin))
		rest.append(sk.get_bone_global_rest(b).basis.get_rotation_quaternion())
	for b in count:
		fix.append(_flip(rest[other[b]]).inverse() * rest[b])
	var new_keys: Array[Array] = []
	for b in count:
		new_keys.append([])
	for i in frames:
		var now: Array[Quaternion] = []
		for b in count:
			var t := a.find_track("Skeleton3D:" + sk.get_bone_name(b), Animation.TYPE_ROTATION_3D)
			var q := a.rotation_track_interpolate(t, i / FPS) if t >= 0 else sk.get_bone_rest(b).basis.get_rotation_quaternion()
			var p := sk.get_bone_parent(b)
			now.append(q if p < 0 else now[p] * q)
		var turned: Array[Quaternion] = []
		for b in count:
			turned.append((_flip(now[other[b]]) * fix[b]).normalized())
		for b in count:
			var p := sk.get_bone_parent(b)
			new_keys[b].append((turned[b] if p < 0 else turned[p].inverse() * turned[b]).normalized())
	for b in count:
		var path := NodePath("Skeleton3D:" + sk.get_bone_name(b))
		var t := a.find_track(path, Animation.TYPE_ROTATION_3D)
		if t >= 0:
			a.remove_track(t)
		t = a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, path)
		for i in frames:
			a.rotation_track_insert_key(t, i / FPS, new_keys[b][i])
	var root := a.find_track("Skeleton3D:Bip01", Animation.TYPE_POSITION_3D)
	for i in a.track_get_key_count(root):
		a.track_set_key_value(root, i, (a.track_get_key_value(root, i) as Vector3) * Vector3(-1, 1, 1))
	var helper := a.find_track("MotionExtractionHelper", Animation.TYPE_ROTATION_3D)
	if helper >= 0:
		var h0: Quaternion = a.rotation_track_interpolate(helper, 0.0)
		for i in a.track_get_key_count(helper):
			a.track_set_key_value(helper, i, _flip((a.track_get_key_value(helper, i) as Quaternion) * h0.inverse()) * h0)

static func _flip(q: Quaternion) -> Quaternion:
	return Quaternion(q.x, -q.y, -q.z, q.w)

## One constant key when the bone does not move.
func _add_rotation(out: Animation, bone: String, keys: Array[Quaternion]) -> void:
	var t := out.add_track(Animation.TYPE_ROTATION_3D)
	out.track_set_path(t, "Skeleton3D:" + bone)
	var still := true
	for q in keys:
		if keys[0].angle_to(q) > 0.002:
			still = false
			break
	for i in (1 if still else keys.size()):
		out.rotation_track_insert_key(t, i / FPS, keys[i])

## Per frame (x, z, heading) that is taken out of the clip. Zero for clips that stay in place.
func _root_motion(a: Animation, frames: int, mode: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var p := a.find_track("Skeleton3D:Bip01", Animation.TYPE_POSITION_3D)
	var r := a.find_track("Skeleton3D:Bip01", Animation.TYPE_ROTATION_3D)
	var helper := a.find_track("MotionExtractionHelper", Animation.TYPE_ROTATION_3D)
	var start := a.position_track_interpolate(p, 0.0) if p >= 0 else Vector3.ZERO
	var end := a.position_track_interpolate(p, a.length) if p >= 0 else Vector3.ZERO
	var yaw := 0.0
	var h0 := a.rotation_track_interpolate(helper, 0.0) if helper >= 0 else Quaternion.IDENTITY
	for i in frames:
		var time := i / FPS
		var v := Vector3.ZERO
		if mode == "walk":
			v.y = (end.z - start.z) * time / a.length
		elif mode == "move" and p >= 0 and r >= 0:
			var pos := a.position_track_interpolate(p, time)
			if helper >= 0:
				var e := Basis(a.rotation_track_interpolate(helper, time) * h0.inverse()).get_euler()
				yaw = lerp_angle(yaw, e.y, 1.0)
			v = Vector3(pos.x, pos.z, yaw)
		out.append(v)
	return out
