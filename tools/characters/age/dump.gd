extends SceneTree
## Writes what masks.py needs to know about the hands of each avatar: where every point of them is in the rest pose and in the
## body texture. Run it with the game's project:
##
##   godot --headless --path GAME --script ABSOLUTE/tools/characters/age/dump.gd -- --out=DIR [--id=a,b]

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var out: String = args["out"]
	DirAccess.make_dir_recursive_absolute(out)
	for id in DirAccess.get_directories_at("res://characters/avatars"):
		if args.has("id") and not id in (args["id"] as String).split(","):
			continue
		var sk: Skeleton3D = (load("res://characters/avatars/%s/%s.scn" % [id, id]) as PackedScene).instantiate()
		var file := FileAccess.open(out.path_join(id + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(_hands(sk)))
		file.close()
		sk.free()
	quit()

func _hands(sk: Skeleton3D) -> Dictionary:
	var joints := {}
	for b in sk.get_bone_count():
		if "Hand" in sk.get_bone_name(b) or "Finger" in sk.get_bone_name(b):
			joints[sk.get_bone_name(b)] = _list(sk.get_bone_global_rest(b).origin)
	var body: MeshInstance3D = sk.get_node("Body")
	var mesh: ArrayMesh = body.mesh
	for s in mesh.get_surface_count():
		if mesh.surface_get_name(s) != "body":
			continue
		var arrays := mesh.surface_get_arrays(s)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var out: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / at.size()
		var verts := []
		for i in at.size():
			var p := Vector3.ZERO
			var n := Vector3.ZERO
			var hand := 0.0
			var most := -1.0
			var main := ""
			for k in per:
				var w := weights[i * per + k]
				if w <= 0.0:
					continue
				var bind := bones[i * per + k]
				var bone := body.skin.get_bind_bone(bind)
				if body.skin.get_bind_name(bind) != &"":
					bone = sk.find_bone(body.skin.get_bind_name(bind))
				var t := sk.get_bone_global_rest(bone) * body.skin.get_bind_pose(bind)
				p += t * at[i] * w
				n += t.basis * out[i] * w
				var name := sk.get_bone_name(bone)
				if joints.has(name):
					hand += w
				if w > most:
					most = w
					main = name
			verts.append(_list(p) + _list(n.normalized()) + [uv[i].x, uv[i].y, hand, main])
		return {"joints": joints, "verts": verts, "faces": Array(arrays[Mesh.ARRAY_INDEX])}
	return {}

static func _list(v: Vector3) -> Array:
	return [snappedf(v.x, 0.00001), snappedf(v.y, 0.00001), snappedf(v.z, 0.00001)]
