extends "dev_stage.gd"
## Two people at desks: typing seen from both sides, and on the phone.

var people: Array[Character] = []

func build() -> void:
	spot(Vector3(2.5, 3.2, 1.5), Vector3(0, 0.9, 0), Palette.TORCH, 16.0, 45.0)
	spot(Vector3(-3.5, 3.0, 2.5), Vector3(0, 1, 0), Palette.MOON, 9.0, 45.0)
	spot(Vector3(0, 3.4, -3.5), Vector3(0, 1.0, 0.3), Palette.MOON, 9.0, 45.0)
	await CharacterFactory.preload_for(["medical_male_01", "business_female_02"])
	people = [seated("medical_male_01", "working", at(-1.3), "builder"), seated("business_female_02", "working", at(1.3), "reviewer")]
	await frames(60)

func shots() -> Array[Dictionary]:
	return [
		{"name": "type_right", "from": Vector3(0.3, 1.45, 1.35), "look": Vector3(-1.3, 0.85, 0.30), "fov": 50.0},
		{"name": "type_left", "from": Vector3(-2.7, 1.35, -0.15), "look": Vector3(-1.3, 0.85, 0.42), "fov": 50.0},
		{"name": "type_f", "from": Vector3(2.75, 1.35, 0.0), "look": Vector3(1.3, 0.88, 0.42), "fov": 50.0},
		{"name": "hands_m", "from": Vector3(-1.75, 1.12, -0.12), "look": Vector3(-1.3, 0.78, 0.26), "fov": 40.0},
		{"name": "hands_f", "from": Vector3(1.75, 1.12, -0.12), "look": Vector3(1.3, 0.78, 0.26), "fov": 40.0},
		{"name": "reach", "from": Vector3(0.3, 1.5, -1.2), "look": Vector3(-1.2, 0.95, 0.2), "fov": 50.0, "do": func() -> void:
			for p in people: p.pick_up_phone()
			await frames(17)},
		{"name": "phone_front", "from": Vector3(-0.5, 1.35, -0.35), "look": Vector3(-1.3, 1.16, 0.45), "fov": 38.0, "do": func() -> void: await frames(40)},
		{"name": "phone_side", "from": Vector3(-0.35, 1.3, 0.55), "look": Vector3(-1.25, 1.16, 0.45), "fov": 38.0},
		{"name": "phone_f", "from": Vector3(2.15, 1.25, -0.2), "look": Vector3(1.32, 1.12, 0.45), "fov": 38.0},
	]
