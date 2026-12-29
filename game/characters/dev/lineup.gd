extends "dev_stage.gd"
## The whole cast in two rows, and one face. Wants a wide window.

func build() -> void:
	spot(Vector3(3, 5, 7), Vector3(0, 1, 0), Color("#FFD9A8"), 34.0, 60.0)
	spot(Vector3(-7, 4, 3), Vector3(0, 1, 0), Palette.MOON, 22.0, 60.0)
	spot(Vector3(0, 5, -6), Vector3(0, 1.2, 0), Palette.MOON, 22.0, 55.0)
	var i := 0
	for e: Dictionary in Cast.roster():
		var sk := Cast.instantiate(e["id"])
		var holder := Node3D.new()
		holder.position = Vector3((i % 13) * 0.95 - 5.7, 0, -1.6 if i < 13 else 0.6)
		add_child(holder)
		holder.add_child(sk)
		var clip := Cast.clips(e["gender"]).get_animation("idle_a")
		Cast.pose(sk, clip, 1.0)
		i += 1

func shots() -> Array[Dictionary]:
	return [
		{"name": "row1", "from": Vector3(0, 1.5, 8.4), "look": Vector3(0, 0.92, -1.6), "fov": 19.0, "do": func() -> void: _front(false)},
		{"name": "row2", "from": Vector3(0, 1.5, 10.6), "look": Vector3(0, 0.92, 0.6), "fov": 19.0, "do": func() -> void: _front(true)},
		{"name": "face", "from": Vector3(-5.7, 1.66, 1.35), "look": Vector3(-5.7, 1.62, 0.6), "fov": 40.0},
	]

func _front(on: bool) -> void:
	for c in get_children():
		if c is Node3D and not c is Light3D and c.get_child_count() == 1 and c.position.z > 0.0:
			c.visible = on
