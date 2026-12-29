extends "dev_stage.gd"
## The five models of reading glasses on five faces.

const CAST: Array[String] = ["male_adult_12", "medical_female_01", "medical_male_03", "female_adult_05", "male_adult_05"]
const STEP := 0.40

func build() -> void:
	spot(Vector3(2.4, 2.5, -2.4), Vector3(0, 1.5, 0), Color("#FFE2BE"), 9.0, 60.0)
	spot(Vector3(-3.4, 2.2, -1.6), Vector3(0, 1.5, 0), Palette.MOON, 6.0, 60.0)
	var eye := Marker3D.new()
	add_child(eye)
	eye.position = Vector3(0, 1.6, -2.4)
	for i in CAST.size():
		var c := person(CAST[i], "unknown", at((2 - i) * STEP), " ")
		c.age.hold(true)
		c.age.show(62.0)
		c.age.wear(AgeGlasses.KINDS[i], i)
		c.look_at_node(eye)
	await frames(50)

func shots() -> Array[Dictionary]:
	return [
		{"name": "front", "from": Vector3(0, 1.62, -2.4), "look": Vector3(0, 1.62, 0), "fov": 10.0, "wait": 3},
		{"name": "side", "from": Vector3(2.6, 1.70, -1.7), "look": Vector3(0, 1.62, 0), "fov": 9.0, "wait": 3},
	]
