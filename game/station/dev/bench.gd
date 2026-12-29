extends Node3D
## Workstations of the fixture in a small stone room, for the screenshot harness.
## --ids=w-builder,w-vite builds only those.

var stations := {}
var _env := WorldEnvironment.new()

func _ready() -> void:
	_env.environment = Moods.make()
	add_child(_env)
	Net.start_fixture("res://dev/fixtures/keep.json")
	var x := 0.0
	var ids := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
	for s: Dictionary in Store.world["sessions"]:
		for w: Dictionary in s["windows"]:
			if not ids.is_empty() and not w["id"] in ids:
				continue
			var ws := Workstation.new()
			add_child(ws)
			ws.position = Vector3(x, 0, 0)
			ws.setup(w, Palette.accent_of(s))
			stations[w["id"]] = ws
			x += 3.0
	_room()

func _room() -> void:
	var floor_ := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(80, 0.2, 12)
	floor_.mesh = plane
	floor_.position = Vector3(24, -0.1, 0)
	floor_.material_override = Mats.get_mat("monastery_stone_floor", 2.4, Color(0.7, 0.7, 0.72))
	add_child(floor_)
	var wall := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(80, 5.5, 0.3)
	wall.mesh = slab
	wall.position = Vector3(24, 2.75, -3.2)
	wall.material_override = Mats.get_mat("castle_brick_01", 2.6, Color(0.62, 0.62, 0.66))
	add_child(wall)
	for i in stations.size() + 2:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(i * 3.0 - 1.5, 3.4, 1.2)
		lamp.light_color = Palette.TORCH if i % 2 else Palette.MOON
		lamp.light_energy = 0.9
		lamp.omni_range = 5.0
		lamp.shadow_enabled = i % 2 == 0
		add_child(lamp)

func _at(id: String) -> Vector3:
	return (stations[id] as Workstation).position

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in stations:
		var p := _at(id)
		out.append({"name": "front_" + id, "from": p + Vector3(0.75, 1.65, 2.1), "look": p + Vector3(0, 0.95, -0.4), "fov": 60.0, "wait": 12})
		out.append({"name": "side_" + id, "from": p + Vector3(-1.45, 1.5, 0.7), "look": p + Vector3(0.1, 0.95, -0.4), "fov": 60.0, "wait": 8})
		out.append({"name": "over_" + id, "from": p + Vector3(0.28, 1.45, 0.62), "look": p + Vector3(-0.05, 1.0, -0.4), "fov": 60.0, "wait": 8})
		var ws := stations[id] as Workstation
		var v := ws.global_transform * ws.terminal_view(ws.terminal_fov())
		out.append({"name": "view_" + id, "from": v.origin, "look": v.origin - v.basis.z, "fov": ws.terminal_fov(), "wait": 4})
		out.append({"name": "back_" + id, "from": p + Vector3(-1.1, 1.5, -2.6), "look": p + Vector3(0.1, 0.7, -0.6), "fov": 60.0, "wait": 4})
	return out
