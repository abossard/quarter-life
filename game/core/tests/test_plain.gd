extends RefCounted
## What the game does for the renderer of browsers. The pictures themselves can only be looked at: tools/shot.sh.

func test_pace_goes_down_and_up() -> String:
	var p := Pace.new()
	Settings.auto_quality = true
	var quality := Settings.quality
	(Engine.get_main_loop() as SceneTree).root.add_child(p)
	var wrong := _walk(p)
	p.free()
	Settings.auto_quality = false
	Settings.quality = quality
	Settings.changed.emit("quality")
	return wrong

func _walk(p: Pace) -> String:
	p.step = Pace.FIRST
	p.judge(1.0 / 30.0, 1.5)
	if p.step != Pace.FIRST:
		return "one slow while was enough"
	p.judge(1.0 / 30.0, 1.5)
	if p.step != Pace.FIRST + 1:
		return "two slow whiles left it at %d" % p.step
	p.judge(1.0 / 10.0, 1.5)
	if p.step != Pace.FIRST + 3 or Settings.quality != Pace.LADDER[p.step]["quality"]:
		return "ten pictures in a second gave step %d, quality %d" % [p.step, Settings.quality]
	for i in 20:
		p.judge(1.0 / 60.0, 1.5)
	if p.step != Pace.FIRST + 2:
		return "half a minute of fluid pictures gave step %d" % p.step
	# The better step was too much, so it is not tried for ever.
	for i in 2:
		p.judge(1.0 / 30.0, 1.5)
	var after := p.step
	for i in 100:
		p.judge(1.0 / 60.0, 1.5)
	return "" if after == Pace.FIRST + 3 and p.step == after else "it went from %d to %d" % [after, p.step]

func test_pixels_of_a_window() -> String:
	for c: Array in [[1.35, Vector2(1440, 900), 1.0], [0.95, Vector2(1440, 900), 0.85], [0.95, Vector2(2880, 1800), 0.45], [0.4, Vector2(3840, 2160), 0.4], [2.6, Vector2(640, 360), 1.0]]:
		if not is_equal_approx(Pace.scale_for(c[0], c[1]), c[2]):
			return "%s megapixels in %s: %.2f" % [c[0], c[1], Pace.scale_for(c[0], c[1])]
	return ""

func test_a_welded_thing_is_as_large() -> String:
	var old := Props.weld
	for id: String in ["chess_set", "vintage_radio_transceiver", "potted_plant_01"]:
		Props.weld = false
		var loose := Props.make(id)
		Props.weld = true
		var one := Props.make(id)
		Props.weld = old
		var a := _box(loose)
		var b := _box(one)
		var pieces := one.find_children("*", "MeshInstance3D", true, false).size()
		loose.free()
		one.free()
		if not a.is_equal_approx(b) and a.position.distance_to(b.position) + a.size.distance_to(b.size) > 0.01:
			return "%s: %s became %s" % [id, a, b]
		if pieces != 1:
			return "%s has still %d pieces" % [id, pieces]
	return ""

func _box(root: Node3D) -> AABB:
	var out := AABB()
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var n: Node = m
		while n is Node3D:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		for v in m.mesh.get_faces():
			out = AABB(t * v, Vector3.ZERO) if out.size == Vector3.ZERO and out.position == Vector3.ZERO else out.expand(t * v)
	return out

func test_shadows_follow_the_quality() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var quality := Settings.quality
	var lamp := OmniLight3D.new()
	tree.root.add_child(lamp)
	var seen: Array[bool] = []
	Settings.quality = 0
	Shades.wish(lamp, 1, 1)
	seen.append(lamp.shadow_enabled)
	Settings.quality = 1
	Shades.tune(tree)
	seen.append(lamp.shadow_enabled)
	Settings.quality = quality
	Shades.tune(tree)
	lamp.free()
	return "" if seen == [false, true] else "shadows: %s" % [seen]

func test_long_work_rests() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var budget := Breath.budget
	Breath.budget = 4.0
	var from := Engine.get_process_frames()
	var longest := 0
	for i in 12:
		var t := Time.get_ticks_usec()
		OS.delay_msec(3)
		longest = maxi(longest, Time.get_ticks_usec() - t)
		await Breath.take()
	Breath.budget = budget
	var frames := Engine.get_process_frames() - from
	return "" if frames >= 4 and frames <= 12 else "12 pieces took %d frames" % frames

func test_small_things_go_out_in_the_distance() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var lamp := OmniLight3D.new()
	lamp.omni_range = 4.0
	var sun := OmniLight3D.new()
	sun.omni_range = 20.0
	var words := Label3D.new()
	words.font_size = 64
	words.pixel_size = 0.1 / 64.0
	var own := Label3D.new()
	own.visibility_range_end = 3.0
	var mug := MeshInstance3D.new()
	mug.mesh = BoxMesh.new()
	mug.scale = Vector3.ONE * 0.1
	var wall := MeshInstance3D.new()
	wall.mesh = BoxMesh.new()
	var all: Array[Node3D] = [lamp, sun, words, own, mug, wall]
	for n in all:
		tree.root.add_child(n)
		Thrift.see_to(n)
	var got := [lamp.distance_fade_enabled, sun.distance_fade_enabled, snappedf(words.visibility_range_end, 0.1), own.visibility_range_end, snappedf(mug.visibility_range_end, 0.1), wall.visibility_range_end]
	for n in all:
		n.free()
	return "" if got == [true, false, 13.0, 3.0, 10.0, 0.0] else str(got)

## A graphics card in a browser gives a material 16 places for pictures, and the engine takes those from the seventh on for the two
## reflections of a room, for shadows and the rest. With one more of its own the browser leaves the whole thing out, without a word
## in the game: on a Mac the people were gone and their glasses stayed.
func test_no_material_has_too_many_pictures() -> String:
	var wrong := ""
	var looked := 0
	var skip := RegEx.create_from_string("(?s)#if CURRENT_RENDERER != RENDERER_COMPATIBILITY\n.*?(#else|#endif)")
	var sampler := RegEx.create_from_string("(?m)^\\s*(instance )?uniform .*sampler")
	for path in _files("res://", ["gdshader", "gd"]):
		for code in FileAccess.get_file_as_string(path).split("shader_type "):
			if not code.begins_with("spatial"):
				continue
			for include in RegEx.create_from_string("#include \"(.+?)\"").search_all(code):
				var from := include.get_string(1)
				code += FileAccess.get_file_as_string(from if from.begins_with("res://") else path.get_base_dir().path_join(from))
			looked += 1
			var n := sampler.search_all(skip.sub(code, "", true)).size()
			if n > 7:
				wrong += "%s has %d pictures. " % [path, n]
	return wrong if looked > 20 else "only %d shaders found" % looked

func _files(dir: String, kinds: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in kinds:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and d != "tests":
			out.append_array(_files(dir.path_join(d), kinds))
	return out
