extends RefCounted
## What the game does for the renderer of browsers. The pictures themselves can only be looked at: tools/shot.sh.

func test_pace_goes_down_and_up() -> String:
	var p := Pace.new(true)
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
	p.step = Pace.PLAIN_FIRST
	p.judge(1.0 / 30.0, 1.5)
	if p.step != Pace.PLAIN_FIRST:
		return "one slow while was enough"
	p.judge(1.0 / 30.0, 1.5)
	if p.step != Pace.PLAIN_FIRST + 1:
		return "two slow whiles left it at %d" % p.step
	p.judge(1.0 / 10.0, 1.5)
	if p.step != Pace.PLAIN_FIRST + 3 or Settings.quality != Pace.PLAIN_LADDER[p.step]["quality"]:
		return "ten pictures in a second gave step %d, quality %d" % [p.step, Settings.quality]
	for i in 20:
		p.judge(1.0 / 60.0, 1.5)
	if p.step != Pace.PLAIN_FIRST + 2:
		return "half a minute of fluid pictures gave step %d" % p.step
	# The better step was too much, so the next try has to wait for longer.
	for i in 2:
		p.judge(1.0 / 30.0, 1.5)
	var after := p.step
	for i in 50:
		p.judge(1.0 / 60.0, 1.5)
	if after != Pace.PLAIN_FIRST + 3 or p.step != after:
		return "it went from %d to %d" % [after, p.step]
	return _crawl(p)

## An hour with machines of several kinds. frame: Callable(step, second) -> seconds of a frame.
func test_pace_comes_to_rest() -> String:
	var steady := func(at: float) -> float: return ceilf(at * 60.0 - 0.01) / 60.0       # a screen with 60 pictures a second
	var pixels := func(step: int) -> float: return Pace.PLAIN_LADDER[step]["pixels"]
	var kinds := {
		# [frame, best and worst step it may end at, most changes in the last half hour]
		"fast": [func(_s: int, _t: float) -> float: return 1.0 / 60.0, 0, 0, 0],
		"saves power": [func(_s: int, _t: float) -> float: return 1.0 / 30.0, Pace.PLAIN_FIRST, Pace.PLAIN_FIRST, 0],
		"old": [func(s: int, _t: float) -> float: return steady.call(0.004 + 0.013 * pixels.call(s)), 3, 4, 14],
		"weak": [func(s: int, _t: float) -> float: return steady.call(0.012 + 0.014 * pixels.call(s)), 2, 2, 0],
		"no graphics card": [func(s: int, _t: float) -> float: return 0.1 + 0.3 * pixels.call(s), 6, 6, 0],
		"walks between a light place and a heavy one": [func(s: int, t: float) -> float: return steady.call((0.004 if fmod(t, 60.0) < 30.0 else 0.012) + 0.007 * pixels.call(s)), 2, 5, 14],
		"stumbles once in ten minutes": [func(_s: int, t: float) -> float: return 0.1 if fmod(t, 600.0) < 5.0 else 1.0 / 60.0, 0, 0, 40],
	}
	var quality := Settings.quality
	Settings.auto_quality = true
	var wrong := ""
	for kind: String in kinds:
		var p := Pace.new(true)
		(Engine.get_main_loop() as SceneTree).root.add_child(p)
		p.step = Pace.PLAIN_FIRST
		var changes := 0
		var t := 0.0
		while t < 3600.0:
			var before := p.step
			p.judge(kinds[kind][0].call(p.step, t), 1.5)
			changes += int(p.step != before and t > 1800.0)
			t += 1.5
		if p.step < kinds[kind][1] or p.step > kinds[kind][2] or changes > kinds[kind][3]:
			wrong += "%s: ends at %d, %d changes in half an hour. " % [kind, p.step, changes]
		p.free()
	Settings.auto_quality = false
	Settings.quality = quality
	Settings.changed.emit("quality")
	return wrong

## A hidden tab is one long frame, a browser without a graphics card has nothing else.
func _crawl(p: Pace) -> String:
	p.step = Pace.PLAIN_FIRST
	p.awake = true
	for i in 6:
		p._process(3.0)
		p._process(1.0 / 60.0)
	if p.step != Pace.PLAIN_FIRST:
		return "single long frames gave step %d" % p.step
	for i in Pace.CRAWL * 2:
		p._process(0.7)
	return "" if p.step == Pace.PLAIN_LADDER.size() - 1 else "nothing but long frames gave step %d" % p.step

## With a graphics card there are more pixels, and a person who gave a quality for this run keeps it.
func test_pace_with_a_graphics_card() -> String:
	var quality := Settings.quality
	var auto := Settings.auto_quality
	var mode := (Engine.get_main_loop() as SceneTree).root.scaling_3d_mode
	Settings.auto_quality = true
	Settings.quality = 1
	var wrong := ""
	var pixels := func(step: int) -> float: return Pace.LADDER[step]["pixels"]
	# seconds of a frame, best and worst step it may end at
	var kinds := {
		"a large one": [func(_s: int) -> float: return 1.0 / 120.0, 0, 0],
		"a laptop": [func(s: int) -> float: return 0.005 + 0.0055 * pixels.call(s) * (1.0 if Pace.LADDER[s]["quality"] < 2 else 1.8), 3, 4],
		"a small laptop": [func(s: int) -> float: return 0.006 + 0.016 * pixels.call(s) * (1.0 if Pace.LADDER[s]["quality"] > 0 else 0.6), 6, 7],
	}
	for kind: String in kinds:
		var p := Pace.new(false)
		(Engine.get_main_loop() as SceneTree).root.add_child(p)
		for i in 1200:
			p.judge(kinds[kind][0].call(p.step), 1.5)
		if p.step < kinds[kind][1] or p.step > kinds[kind][2]:
			wrong += "%s: ends at %d. " % [kind, p.step]
		p.free()
	Settings.quality = 2
	var given := Pace.new(false)
	given.pinned = true
	(Engine.get_main_loop() as SceneTree).root.add_child(given)
	given.awake = true
	for i in 200:
		given._process(0.1)
	if given.step != Pace.FIXED[2] or Settings.quality != 2:
		wrong += "the quality for this run became step %d" % given.step
	given.free()
	Settings.auto_quality = auto
	Settings.quality = quality
	(Engine.get_main_loop() as SceneTree).root.scaling_3d_mode = mode
	Settings.changed.emit("quality")
	return wrong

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

## Where a picture of the loading screen takes long, more is built between two of them. Who walks has the frames as ever.
func test_a_slow_picture_gives_the_work_more_time() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var slow := Timer.new()          # any node that is asked in every frame
	slow.set_script(preload("res://core/tests/slow.gd"))
	tree.root.add_child(slow)
	var budget := Breath.budget
	var frames: Array[int] = []
	for b: float in [Breath.LOADING, Breath.WALKING]:
		Breath.budget = b
		await tree.process_frame
		var from := Engine.get_process_frames()
		for i in 24:
			OS.delay_msec(15)
			await Breath.take()
		frames.append(Engine.get_process_frames() - from)
	Breath.budget = budget
	slow.free()
	return "" if frames[0] * 2 <= frames[1] and frames[1] >= 20 else "%s frames while loading and while walking" % [frames]

## Several rooms can be built at the same time, and still the frame belongs to the person who walks.
func test_two_who_build_share_a_frame() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var budget := Breath.budget
	Breath.budget = 6.0
	var worked := {}
	var done := [0]
	var build := func() -> void:
		for i in 8:
			OS.delay_msec(4)
			var f := Engine.get_process_frames()
			worked[f] = int(worked.get(f, 0)) + 4
			await Breath.take()
		done[0] += 1
	await tree.process_frame
	for i in 4:
		build.call()
	for i in 200:
		if done[0] == 4:
			break
		await tree.process_frame
	Breath.budget = budget
	worked.erase(worked.keys()[0])     # in the first frame nobody knew of the others
	return "" if done[0] == 4 and worked.values().max() <= 12 else "%d of 4 done, %d ms in one frame" % [done[0], worked.values().max()]

func test_what_grows_is_judged_when_it_is_grown() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var watch := Thrift.new()
	tree.root.add_child(watch)
	var cup := MeshInstance3D.new()
	cup.mesh = BoxMesh.new()
	(cup.mesh as BoxMesh).size = Vector3.ONE * 0.2
	cup.scale = Vector3.ONE * 0.001
	tree.root.add_child(cup)
	await tree.create_timer(0.3).timeout
	cup.scale = Vector3.ONE
	await tree.create_timer(Thrift.GROWN + 0.5).timeout
	for i in 200:
		if cup.visibility_range_end > 0.0:
			break
		await tree.process_frame
	var got := cup.visibility_range_end
	cup.free()
	watch.free()
	return "" if is_equal_approx(got, 20.0) else "a cup of 20 cm is seen up to %.1f m" % got

func test_the_mist_knows_each_lamp_once() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var haze := Haze.new()
	tree.root.add_child(haze)
	var before := haze._lamps.size()
	var lamp := OmniLight3D.new()
	var holder := Node3D.new()
	tree.root.add_child(holder)
	tree.root.add_child(lamp)
	lamp.reparent(holder)
	var small := SubViewport.new()
	small.own_world_3d = true
	small.add_child(OmniLight3D.new())
	tree.root.add_child(small)
	var got := haze._lamps.size() - before
	for n: Node in [holder, small, haze]:
		n.free()
	return "" if got == 1 else "%d lamps instead of one" % got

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

## The door is 2 m wide and 3 m high and looks to the south; the eye stands 6 m before it.
func test_one_sees_through_a_door_what_is_behind_it() -> String:
	var door := Peephole.new(Transform3D(Basis.IDENTITY, Vector3(10, 7, -5)), 1.0, 3.0)
	var eye := Vector3(10, 8.6, 1)
	for c: Array in [["straight on", Vector3(9, 7, -20), true], ["far to the side", Vector3(20, 7, -12), false], ["above", Vector3(9.5, 15, -9), false], ["beside the door, in the wall", Vector3(13, 7, -5.4), false],
		["on this side", Vector3(20, 7, 0), true], ["far away and a little to the side", Vector3(14, 7, -40), true]]:
		if door.shows(eye, AABB(c[1], Vector3.ONE)) != c[2]:
			return "%s: %s" % [c[0], not c[2]]
	return "" if door.shows(Vector3(10, 8.6, -4.8), AABB(Vector3(20, 7, -12), Vector3.ONE)) else "who stands in the door sees everything"

## Between two looks nothing may be missing that the eye has come to see.
func test_who_walks_to_a_door_sees_all_that_is_behind_it() -> String:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var door := Peephole.new(Transform3D.IDENTITY, 1.2, 3.0)
	for i in 40000:
		var eye := Vector3(dice.randf_range(-6, 6), dice.randf_range(1.2, 2.2), dice.randf_range(0.6, 14))
		var to := eye + Vector3(dice.randf_range(-1, 1), dice.randf_range(-0.2, 0.2), dice.randf_range(-1, 1)).normalized() * door.step(eye) * dice.randf()
		var through := Vector3(dice.randf_range(-1.2, 1.2), dice.randf_range(0, 3), 0)
		var thing := to + (through - to) * (1.0 + dice.randf_range(0.05, 25.0) / to.z)
		if not door.shows(eye, AABB(thing - Vector3.ONE * 0.01, Vector3.ONE * 0.02)):
			return "from %s to %s: %s is missing" % [eye, to, thing]
	return ""

func test_furniture_gets_a_dark_spot_and_what_hangs_does_not() -> String:
	if not Moods.plain():
		return ""
	var room := Node3D.new()
	Contact.spread(room, [[Vector3(1, 0.5, 2), Vector3(1, 1, 0.6), 0.4], [Vector3(0, 1.4, 0), Vector3(0.5, 0.8, 0.3), Basis.IDENTITY], [Vector3(3, 0.02, 0), Vector3(2, 0.04, 2), 0.0]])
	var count := (room.get_child(0) as MultiMeshInstance3D).multimesh.instance_count
	room.free()
	return "" if count == 1 else "%d spots" % count
