extends "dev_stage.gd"
## The same six people from twenty-two to seventy-seven: a row of portraits, a row full length and one from the side for each age. Wants a wide window.

const AGES: Array[int] = [22, 35, 45, 60, 77]
const CAST: Array[String] = ["male_adult_12", "medical_female_01", "business_female_02", "medical_male_01", "chef_female_01", "wood_male_01"]
const STEP := 0.46              ## shoulder to shoulder for portraits
const APART := 0.66             ## and with room for the arms

var people: Array[Character] = []
var _eye := Marker3D.new()
var _typists: Array[Character] = []

func build() -> void:
	add_child(_eye)
	spot(Vector3(2.4, 2.5, -2.4), Vector3(0, 1.5, 0), Color("#FFE2BE"), 12.0, 60.0)
	spot(Vector3(-3.4, 2.2, -1.6), Vector3(0, 1.5, 0), Palette.MOON, 6.0, 60.0)
	spot(Vector3(0.5, 2.9, 2.6), Vector3(0, 1.5, 0), Palette.MOON, 8.0, 60.0)
	await CharacterFactory.preload_for(cast())
	for i in cast().size():
		people.append(person(cast()[i], "unknown", at((cast().size() - 1) * 0.5 * STEP - i * STEP), " "))
	await frames(10)

func cast() -> Array[String]:
	return CAST

func _be(years: float, eye: Vector3, step := STEP) -> void:
	_eye.position = eye
	for i in people.size():
		var c := people[i]
		c.position = Vector3((people.size() - 1) * 0.5 * step - i * step, 0, 0)
		c.age.show(years)
		c.age.hold(true)
		c.look_at_node(_eye)
		c.tag.hide()
	await frames(50)

## From the side the back tells the age: one behind the other, all looking ahead.
func _in_file(years: float) -> void:
	await _be(years, Vector3(0, 1.6, -30.0))
	for i in people.size():
		people[i].position = Vector3((i - 2.5) * 0.25, 0, (i - 2.5) * 0.62)
	await frames(5)

## Two who type, with the picture close to their hands.
func _type(years: float) -> void:
	if _typists.is_empty():
		for i in 2:
			var c := seated(["business_female_02", "male_adult_12"][i], "working", at(8.0 + i * 3.0), " ")
			c.behaviour.interrupt()
			c.rig.typing_goal = 1.0
			spot(Vector3(6.8 + i * 3.0, 2.6, -0.9), Vector3(8.0 + i * 3.0, 0.9, 0.2), Color("#FFE2BE"), 3.0, 45.0)
			_typists.append(c)
	for c in _typists:
		c.age.show(years)
		c.age.hold(true)
	await frames(60)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in AGES:
		out.append({"name": "face_%d" % a, "from": Vector3(0, 1.62, -2.9), "look": Vector3(0, 1.60, 0), "fov": 9.0, "wait": 3, "do": _be.bind(a, Vector3(0, 1.62, -2.9))})
	for a in AGES:
		out.append({"name": "body_%d" % a, "from": Vector3(-1.9, 1.3, -4.6), "look": Vector3(-0.05, 0.93, 0), "fov": 25.0, "wait": 3, "do": _be.bind(a, Vector3(-1.9, 1.5, -4.6), APART)})
	for a in AGES:
		out.append({"name": "side_%d" % a, "from": Vector3(-6.0, 1.45, -1.2), "look": Vector3(0, 1.05, 0), "fov": 16.0, "wait": 3, "do": _in_file.bind(a)})
	for i in 2:
		for a: int in [22, 77]:
			out.append({"name": "hands_%d_%d" % [i, a], "from": Vector3(7.68 + i * 3.0, 1.20, 0.0), "look": Vector3(8.0 + i * 3.0, 0.80, 0.18), "fov": 40.0, "wait": 3, "do": _type.bind(a)})
			out.append({"name": "desk_%d_%d" % [i, a], "from": Vector3(6.9 + i * 3.0, 1.35, -0.2), "look": Vector3(8.0 + i * 3.0, 1.0, 0.15), "fov": 45.0, "wait": 3, "do": _type.bind(a)})
	for i in CAST.size():
		var x := (CAST.size() - 1) * 0.5 * STEP - i * STEP
		for a in AGES:
			out.append({"name": "close_%d_%d" % [i, a], "from": Vector3(x - 0.12, 1.62, -0.75), "look": Vector3(x, 1.60, 0), "fov": 26.0, "wait": 3, "do": _be.bind(a, Vector3(x - 0.12, 1.62, -0.75))})
	return out
