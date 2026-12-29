extends Node
## The four technical themes: they build, stay in their room, and follow the activity.

const STAND_IN := preload("res://rooms/dev2/stand_in_shell.gd")
const THEMES: Array[String] = ["reactor_crypt", "signals_room", "foundry", "glasshouse"]
## The inside and the thickness of the walls. What goes further shows up next door.
const SPACE := AABB(Vector3(-6.9, -0.35, -16.4), Vector3(13.8, 6.25, 16.7))
const KEYS: Array[String] = ["wall", "floor", "ceiling", "trim", "ceiling_kind", "height", "windows"]

func _with(id: String) -> Node3D:
	var shell: Node3D = STAND_IN.new()
	add_child(shell)
	await shell.build(id)
	return shell

func test_build_and_budget() -> String:
	for id in THEMES:
		var shell := await _with(id)
		var theme: RoomTheme = shell.theme
		var given := theme.shell()
		for k in KEYS:
			if not given.has(k):
				return "%s: shell() lacks %s" % [id, k]
		var lights := 0
		var shadows := 0
		for n: Node in theme.find_children("*", "Light3D", true, false):
			lights += 1
			shadows += int((n as Light3D).shadow_enabled)
		if lights > 10 or shadows > 3:
			return "%s: %d lights, %d with shadows" % [id, lights, shadows]
		for n: Node in theme.find_children("*", "MeshInstance3D", true, false):
			var m := n as MeshInstance3D
			if not SPACE.encloses(m.global_transform * m.get_aabb()):
				for v in m.mesh.get_faces():
					if not SPACE.has_point(m.global_transform * v):
						return "%s: %s leaves the room at %s" % [id, m.name, m.global_transform * v]
		if theme.idle_spots().is_empty():
			return id + ": no idle spots"
		shell.free()
	return ""

func test_activity_changes_the_light() -> String:
	for id in THEMES:
		var shell := await _with(id)
		var theme: RoomTheme = shell.theme
		var sums: Array[float] = []
		for level: float in [0.05, 1.0]:
			theme.set_activity(level)
			var sum := 0.0
			for i in 400:
				theme._process(0.05)
				if i >= 200:
					for n: Node in theme.find_children("*", "Light3D", true, false):
						sum += (n as Light3D).light_energy
			sums.append(sum / 200.0)
		if sums[1] < sums[0] * 1.15:
			return "%s: light energy %.1f asleep, %.1f busy" % [id, sums[0], sums[1]]
		shell.free()
	return ""

## The ladle passes over people's heads, never through them, and never jumps.
func test_crane_keeps_clear() -> String:
	var shell := await _with("foundry")
	var theme: RoomTheme = shell.theme
	theme.set_activity(1.0)
	var ladle := theme.get_node("Bridge/Trolley/Hook/Ladle") as Node3D
	var last := Vector3.INF
	var far := 0.0
	for i in 3000:
		theme._process(1.0 / 30.0)
		var p := ladle.global_position
		if last != Vector3.INF and p.distance_to(last) > 0.35:
			return "the ladle jumps from %s to %s" % [last, p]
		last = p
		far = maxf(far, p.z)
		if p.z > theme.idle_spots()[0]["transform"].origin.z + 1.5 and p.y - 0.36 < 2.2:
			return "the ladle hangs at %.2f m over the floor at %s" % [p.y - 0.36, p]
	shell.free()
	return "" if far > -8.0 else "the crane stays at the furnace (%.1f)" % far
