extends SceneTree
## Loads every script and scene, then runs every res://**/tests/test_*.gd: a RefCounted or Node with test_* methods
## that return "" when good, or what is wrong. Methods may be coroutines. A script error while a test runs is a fault too.
## After --: --only=ui,level runs the tests of these folders alone and loads nothing else, --only=none only loads.
## --plain=1 tests what is built for the renderer of browsers.
## --test=sleep runs only tests with "sleep" in the name of the file or the method.

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var bad := 0
	var count := 0
	var faults := (load("res://dev/script_faults.gd") as GDScript).new() as Logger
	OS.add_logger(faults)
	var only := PackedStringArray()
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--test="):
			part = a.trim_prefix("--test=")
		elif a == "--plain=1":
			(load("res://core/moods.gd") as GDScript).call("pretend")
	for f in _files("res://"):
		if not only.is_empty() and only[0] != "none":
			break
		if f.ends_with(".gd") or f.ends_with(".tscn") or f.ends_with(".gdshader"):
			count += 1
			var r: Resource = load(f)
			if r == null or (r is GDScript and not (r as GDScript).can_instantiate()):
				bad += 1
				printerr("LOAD FAILED ", f)
	if count > 0:
		print("loaded ", count, " files, ", bad, " bad")
	var ran := 0
	for f in _files("res://"):
		if "/tests/test_" in f and f.ends_with(".gd") and (only.is_empty() or f.get_slice("/", 2) in only):
			var script := load(f) as GDScript
			if script == null or not script.can_instantiate():
				bad += 1
				printerr("FAIL ", f, ": it does not load")
				continue
			var t: Object = script.new()
			if t is Node:
				root.add_child(t)
			for m in t.get_method_list():
				if (m["name"] as String).begins_with("test_") and (part == "" or part in (m["name"] as String) or part in f.get_file()):
					ran += 1
					print("> ", f, " ", m["name"])
					var began := Time.get_ticks_msec()
					var res: Variant = await t.call(m["name"])
					if Time.get_ticks_msec() - began > 20000:
						print("slow: ", m["name"], " took ", (Time.get_ticks_msec() - began) / 1000, " s")
					for i in 2:
						await process_frame       # what the test leaves behind is its own affair, and not that of the next one
					var heard: PackedStringArray = faults.call("take")
					if res is String and res != "" or not heard.is_empty():
						bad += 1
						printerr("FAIL ", f, " ", m["name"], ": ", res if res is String and res != "" else heard[0])
			if t is Node:
				t.queue_free()
	OS.remove_logger(faults)
	print("ran ", ran, " tests, ", bad, " bad in all" if only.is_empty() else " bad in " + ",".join(only))
	quit(1 if bad > 0 else 0)

func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and d != "assets":
			out.append_array(_files(dir.path_join(d)))
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
	return out
