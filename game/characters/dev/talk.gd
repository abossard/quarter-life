extends "dev_stage.gd"
## People with each other and with things: a talk, a visit at the desk, a call away from the desk, coffee, papers, a wave.

const WORDS := [[0, 10, 0.9], [140, 13, 0.8], [260, 1, 0.9], [330, 11, 0.8], [470, 8, 0.7], [560, 10, 1.0], [700, 7, 0.8], [820, 14, 0.8], [960, 4, 0.7], [1100, 12, 0.9], [1250, 10, 0.8]]

var _all: Array[Character] = []
var _idlers: Array[Character] = []

func build() -> void:
	for i in range(-1, 6):
		var x := i * 5.0
		spot(Vector3(x + 1.8, 3.2, 2.6), Vector3(x, 1.1, 0), Color("#FFD9A8"), 7.0, 40.0)
		spot(Vector3(x - 2.4, 2.8, 2.0), Vector3(x, 1.2, 0), Palette.TORCH, 4.0, 40.0, false)
		spot(Vector3(x, 3.4, -3.0), Vector3(x, 1.2, 0), Palette.MOON, 7.0, 40.0, false)
	await CharacterFactory.preload_for(["medical_male_03", "pilot_female_01", "business_female_02", "construction_male_05", "male_adult_12", "business_male_04", "medical_male_01", "medical_female_03", "delivery_male_01"])
	_pair(person("medical_male_03", "unknown", at(-0.55, 0, -PI / 2), " "), person("pilot_female_01", "unknown", at(0.55, 0, PI / 2), " "))
	var guest := person("construction_male_05", "unknown", Transform3D.IDENTITY, " ")
	var host := seated("business_female_02", "working", at(5.0, -0.6, PI), " ")
	guest.global_transform = host.station.visitor.global_transform
	_pair(guest, host)
	_all.append(person("male_adult_12", "unknown", at(9.6, 0, 2.9), " "))
	_all.append(person("medical_female_03", "unknown", at(10.4, 0, 3.6), " "))
	await frames(6)
	for c: Character in [_all[4], _all[5]]:
		c.pick_up_phone()
	await frames(70)
	_all[4].speak(null, _long(), "phone")
	var drinker := person("business_male_04", "unknown", at(15.0, 0, PI - 0.4), " ")
	var reader := person("medical_male_01", "unknown", at(20.0, 0, PI + 0.4), " ")
	var reader_f := person("medical_female_03", "unknown", at(21.0, 0, PI - 0.2), " ")
	var waver := person("delivery_male_01", "unknown", at(25.0, 0, PI), " ")
	await frames(4)
	for c: Character in [drinker, reader, reader_f, waver]:
		c.behaviour.interrupt()
	drinker.hold("mug")
	drinker.mixer.play(&"hold_cup", 0.1, 1.0, 4.0)
	for c: Character in [reader, reader_f]:
		c.mixer.play(&"read", 0.1, 1.0, 4.0)
		c.hold("papers")
	waver.play_once(&"wave_a")
	waver.face.mood = "friendly"
	for i in 2:
		_idlers.append(person(["female_adult_05", "male_adult_16"][i], "idle", at(-6.3 + i * 2.6), " "))
	await frames(38)

func _pair(speaker: Character, hearer: Character) -> void:
	_all.append_array([speaker, hearer])
	speaker.look_at_node(hearer)
	hearer.look_at_node(speaker)
	hearer.listen(true)
	speaker.speak(null, _long(), "face")

func _long() -> Array:
	var out := []
	for i in 12:
		for w: Array in WORDS:
			out.append([w[0] + i * 1400, w[1], w[2]])
	return out

func shots() -> Array[Dictionary]:
	return [
		{"name": "face_to_face", "from": Vector3(0.2, 1.5, 2.5), "look": Vector3(0, 1.15, 0), "fov": 42.0},
		{"name": "at_the_desk", "from": Vector3(2.9, 1.7, 0.6), "look": Vector3(4.7, 1.0, -1.6), "fov": 50.0},
		{"name": "phone_standing", "from": Vector3(9.7, 1.5, 2.3), "look": Vector3(10.0, 1.2, 0), "fov": 42.0},
		{"name": "coffee", "from": Vector3(15.2, 1.5, 1.7), "look": Vector3(15.0, 1.2, 0), "fov": 42.0},
		{"name": "papers", "from": Vector3(20.6, 1.6, 2.3), "look": Vector3(20.5, 1.15, 0), "fov": 42.0},
		{"name": "wave", "from": Vector3(24.8, 1.5, 2.4), "look": Vector3(25.0, 1.15, 0), "fov": 42.0},
		{"name": "small_talk", "from": Vector3(-5.0, 1.5, 3.0), "look": Vector3(-5.0, 1.1, 0), "fov": 46.0, "do": func() -> void: await _meet()},
		{"name": "drink", "from": Vector3(15.2, 1.5, 1.7), "look": Vector3(15.0, 1.25, 0), "fov": 42.0, "do": func() -> void:
			for c in _drinkers():
				c.mixer.play(&"drink", 0.2, 1.0, 21.5)
			await frames(75)},
	]

func _meet() -> void:
	while not _idlers[0].face.murmuring and not _idlers[1].face.murmuring:
		await frames(1)
	await frames(70)

func _drinkers() -> Array:
	return find_children("*", "Character", false, false).filter(func(c: Character) -> bool: return c.avatar == "business_male_04")
