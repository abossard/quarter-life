extends SceneTree
## Measures every prop and writes assets/props/catalog.json. Run after the asset pipeline.
func _initialize() -> void:
	var out := {}
	for id in DirAccess.get_directories_at("res://assets/props"):
		var ps: PackedScene = load("res://assets/props/%s/%s.gltf" % [id, id])
		var n := ps.instantiate()
		var box := AABB()
		var first := true
		var tris := 0
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var t := Transform3D.IDENTITY
			var p: Node = mi
			while p != null and p is Node3D:
				t = (p as Node3D).transform * t
				p = p.get_parent()
			var b: AABB = t * mi.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
			for s in mi.mesh.get_surface_count():
				tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var r := []
		for v in [box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z]:
			r.append(snappedf(v, 0.001))
		out[id] = {"aabb": r, "tris": tris}
		n.free()
	var f := FileAccess.open("res://assets/props/catalog.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " ", true))
	print("measured ", out.size())
	quit()
