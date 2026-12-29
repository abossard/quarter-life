extends Node3D
## The cat alone, from all sides and in white light.

var _eye := Camera3D.new()

func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color("#6E7072")
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color("#A9B4C4")
	we.environment.ambient_light_energy = 0.45
	we.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.7, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(3, 3)
	ground.material_override = Mats.plain(Color("#8C8674"), 0.9)
	add_child(ground)
	var cat := OfficeCat.new()
	add_child(cat)
	cat.build()
	add_child(_eye)
	_eye.current = true
	_eye.fov = 30.0

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in 6:
		var a := TAU * i / 6.0
		out.append({"name": "side%d" % i, "do": func() -> void: _eye.look_at_from_position(Vector3(cos(a) * 0.75, 0.42, sin(a) * 0.75), Vector3(0, 0.06, 0))})
	return out
