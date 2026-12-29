extends "dev_stage.gd"
## Twenty-four people in one hall, with numbers for what they cost. Level of detail is on, unlike in the other scenes.

var people: Array[Character] = []

func build() -> void:
	Character.always_animate = false
	for i in 3:
		spot(Vector3(i * 6.0 - 6.0, 5.0, 5.0), Vector3(i * 5.0 - 5.0, 0.5, -3.0), [Palette.TORCH, Color("#FFD9A8"), Palette.TORCH][i], 30.0, 55.0)
	spot(Vector3(0, 5, -14), Vector3(0, 0.5, -4), Palette.MOON, 40.0, 60.0, false)
	var ids: Array = Cast.roster().map(func(e: Dictionary) -> String: return e["id"])
	await CharacterFactory.preload_for(ids)
	var states: Array[String] = ["working", "working", "idle", "needs_input", "working", "done", "errored", "limit_reached"]
	for i in 24:
		var column := i % 6
		var row := i / 6
		people.append(seated(ids[i], states[i % 8], at(column * 2.5 - 6.25 + row * 0.4, -row * 3.4)))
	await frames(420)

func shots() -> Array[Dictionary]:
	return [
		{"name": "crowd", "from": Vector3(-3.4, 2.5, 5.6), "look": Vector3(0.6, 0.6, -3.0), "fov": 66.0, "wait": 6},
		{"name": "aisle", "from": Vector3(-7.6, 1.65, 2.6), "look": Vector3(0, 0.9, -3.2), "fov": 70.0, "wait": 6, "do": func() -> void: _count()},
	]

## Steps everybody by hand, first with the level of detail and then without, and says what a frame of 1/60 s costs.
func _count() -> void:
	for c in people:
		c.set_process(false)
	var cost := {}
	for full: bool in [false, true]:
		Character.always_animate = full
		var start := Time.get_ticks_usec()
		for i in 240:
			for c in people:
				c._process(1.0 / 60.0)
		cost[full] = (Time.get_ticks_usec() - start) / 240000.0
	Character.always_animate = false
	for c in people:
		c.set_process(true)
	var r := func(i: Performance.Monitor) -> int: return int(Performance.get_monitor(i))
	print("24 people: %.2f ms per frame, %.2f ms at full detail; %d draw calls, %d primitives, %d MB of video memory" % [cost[false], cost[true],
		r.call(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), r.call(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), r.call(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
