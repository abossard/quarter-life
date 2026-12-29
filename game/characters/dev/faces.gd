extends "dev_stage.gd"
## Close-ups. Row one: one face with eight visemes. Row two: eight people, each in another mood.

const VISEMES: Array[int] = [10, 13, 14, 1, 2, 7, 11, 6]      # aa O U PP FF SS E CH
const MOODS: Array[String] = ["happy", "angry", "alert", "weary", "focus", "doubt", "friendly", "calm"]
const CAST: Array[String] = ["medical_female_01", "male_adult_12", "business_female_02", "medical_male_03", "construction_male_03", "female_adult_05", "security_male_01", "chef_female_01"]
const STEP := 0.42

var talkers: Array[Character] = []
var others: Array[Character] = []
var _eye := Marker3D.new()

func build() -> void:
	add_child(_eye)
	for z: float in [0.0, 12.0]:
		spot(Vector3(1.8, 2.6, z - 2.6), Vector3(0, 1.6, z), Palette.TORCH, 7.0, 60.0)
		spot(Vector3(-3.2, 2.4, z - 1.6), Vector3(0, 1.6, z), Palette.MOON, 4.0, 60.0)
		spot(Vector3(0.5, 2.8, z + 2.6), Vector3(0, 1.6, z), Palette.MOON, 6.0, 60.0)
	await CharacterFactory.preload_for(CAST)
	for i in 8:
		talkers.append(person("medical_male_01" if i % 2 else "medical_female_03", "unknown", at((3.5 - i) * STEP), " "))
		others.append(person(CAST[i], "unknown", at((3.5 - i) * STEP, 12.0), " "))
	await frames(10)

func _look(from: Vector3) -> void:
	_eye.position = from
	for i in 8:
		for c: Character in [talkers[i], others[i]]:
			c.look_at_node(_eye)
			c.tag.hide()
		talkers[i].face.start([[0, VISEMES[i], 1.0]], null)
		others[i].face.mood = MOODS[i]
	await frames(50)

func _shot(id: String, x: float, z: float, y := 1.60, back := 1.15, fov := 44.0) -> Dictionary:
	var from := Vector3(x, y, z - back)
	return {"name": id, "from": from, "look": Vector3(x, y - 0.04, z), "fov": fov, "wait": 3, "do": func() -> void: await _look(from)}

func shots() -> Array[Dictionary]:
	return [
		_shot("lips_a", STEP * 2.0, 0.0), _shot("lips_b", -STEP * 2.0, 0.0),
		_shot("mood_a", STEP * 2.0, 12.0), _shot("mood_b", -STEP * 2.0, 12.0),
		_shot("close", STEP * 1.5, 12.0, 1.60, 0.55, 40.0),
	]
