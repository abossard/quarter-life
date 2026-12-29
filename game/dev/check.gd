extends SceneTree
## Loads every script and scene, then runs every res://**/tests/test_*.gd: a RefCounted or Node with test_* methods
## that return "" when good, or what is wrong. Methods may be coroutines.

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var bad := 0
	var count := 0
	for f in _files("res://"):
		if f.ends_with(".gd") or f.ends_with(".tscn") or f.ends_with(".gdshader"):
			count += 1
			var r: Resource = load(f)
			if r == null or (r is GDScript and not (r as GDScript).can_instantiate()):
				bad += 1
				printerr("LOAD FAILED ", f)
	print("loaded ", count, " files, ", bad, " bad")
	var ran := 0
	for f in _files("res://"):
		if "/tests/test_" in f and f.ends_with(".gd"):
			var t: Object = (load(f) as GDScript).new()
			if t is Node:
				root.add_child(t)
			for m in t.get_method_list():
				if (m["name"] as String).begins_with("test_"):
					ran += 1
					var res: Variant = await t.call(m["name"])
					if res is String and res != "":
						bad += 1
						printerr("FAIL ", f, " ", m["name"], ": ", res)
			if t is Node:
				t.queue_free()
	print("ran ", ran, " tests, ", bad, " bad in all")
	quit(1 if bad > 0 else 0)

func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and d != "assets":
			out.append_array(_files(dir.path_join(d)))
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
	return out
