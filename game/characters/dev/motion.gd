extends "dev_stage.gd"
## Film strips in one picture: the same person several times, each a moment later in the same act. Wants a wide window.

const SIT := [40, 62, 78, 90, 102, 114, 150]     ## frames after the wish to sit down
const RISE := [0, 12, 22, 32, 44, 56, 80]        ## and to get up

var walkers: Array[Character] = []
var sitters: Array[Character] = []
var risers: Array[Character] = []

func build() -> void:
	for z: float in [0.0, 12.0, 24.0]:
		spot(Vector3(4, 4.5, z + 4.5), Vector3(1, 0.9, z), Color("#FFD9A8"), 26.0, 60.0)
		spot(Vector3(-5, 4, z + 3), Vector3(-1, 1, z), Palette.MOON, 16.0, 60.0)
	await CharacterFactory.preload_for(["business_male_05", "medical_female_01", "medical_male_03"])
	for i in 9:
		walkers.append(person("business_male_05", "unknown", at(-5.2 + i * 1.12, 0, -PI / 2), " "))
	for i in 7:
		sitters.append(seated("medical_female_01", "errored", at(i * 2.0 - 6.4, 12.0, -PI / 2), " "))
		risers.append(seated("medical_male_03", "unknown", at(i * 2.0 - 6.4, 24.0, -PI / 2), " "))
	await frames(8)
	for i in 9:
		walkers[i].walk_to(at(9, 0))
		await frames(4)
	await frames(26)
	_freeze(walkers)
	await frames(200)
	await _strip(sitters, SIT, "unknown")
	await _strip(risers, RISE, "needs_input")

func _strip(cast: Array[Character], times: Array, state: String) -> void:
	for f: int in int(times[-1]) + 1:
		for i in cast.size():
			if times[-1] - times[i] == f:
				cast[i].apply({"name": " ", "state": state})
		if f < times[-1]:
			await frames(1)
	_freeze(cast)

func _freeze(list: Array[Character]) -> void:
	for c in list:
		c.process_mode = Node.PROCESS_MODE_DISABLED

func shots() -> Array[Dictionary]:
	return [
		{"name": "walk", "from": Vector3(0.9, 1.3, 7.2), "look": Vector3(0.9, 0.9, 0), "fov": 22.0},
		{"name": "sit", "from": Vector3(0.2, 1.5, 21.0), "look": Vector3(0.2, 0.85, 12.0), "fov": 22.0},
		{"name": "rise", "from": Vector3(0.2, 1.5, 33.0), "look": Vector3(0.2, 0.85, 24.0), "fov": 22.0},
	]
