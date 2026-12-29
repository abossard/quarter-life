extends Node
## Growing old: no jump, never backwards, and not twice.

func _person(id: String, avatar: String, hours := -1.0) -> Character:
	Character.always_animate = true
	var agent := {"name": id, "state": "unknown", "avatar": avatar}
	if hours >= 0.0:
		agent["since"] = Store.now_ms() - hours * 3600000.0
	var c := CharacterFactory.create({"id": id, "agent": agent})
	add_child(c)
	return c

func _life(c: Character) -> Vector4:
	var v: Variant = (c.skeleton.get_node("Face") as MeshInstance3D).get_instance_shader_parameter(&"life")
	return v if v is Vector4 else Vector4.ZERO

func test_everybody_can_grow_old() -> String:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterAge.DIR + "index.json"))
	for e: Dictionary in Cast.roster():
		var id: String = e["id"]
		if not ResourceLoader.exists(CharacterAge.DIR + "masks/%s.webp" % id):
			return id + " has no mask"
		if (index.get(id, {}) as Dictionary).has("hands") != ResourceLoader.exists(CharacterAge.DIR + "hands/%s.webp" % id):
			return "where are the hands of %s?" % id       # who wears gloves has neither
		if ResourceLoader.exists(Cast.DIR + "avatars/%s/opacity_col.webp" % id) and not ResourceLoader.exists(CharacterAge.DIR + "masks/%s_opacity.webp" % id):
			return id + " keeps young strands of hair"
		if not CharacterAge.LOOKS.has(id):
			return "how old does %s look?" % id
	return ""

func test_the_years_never_jump_or_run_back() -> String:
	for avatar: String in ["medical_female_01", "male_adult_12", "medical_male_03", "security_male_01"]:
		var c := _person("curve " + avatar, avatar)
		c.age.hold(true)
		var before := Vector4.ZERO
		var out := ""
		var y := People.YOUNGEST
		while y <= People.OLDEST and out == "":
			c.age.show(y)
			var life := _life(c)
			if not life.is_finite() or absf(life.x) > 1.0 or absf(life.y) > 1.0 or life.z < 0.0 or life.z > 1.0:
				out = "%s at %.1f: %s" % [avatar, y, life]
			if y > People.YOUNGEST:
				var step := life - before
				if step.x < -0.0001 or step.y < -0.0001 or step.z < -0.0001:
					out = "%s gets younger at %.1f" % [avatar, y]
				elif maxf(step.x, maxf(step.y, step.z)) > 0.05:
					out = "%s jumps at %.1f by %s" % [avatar, y, step]
			before = life
			y += 0.25
		if out == "" and (before.x < 0.25 or before.z < 0.10):
			out = "%s at the end of the day: %s" % [avatar, before]
		c.free()
		if out != "":
			return out
	return ""

func test_an_old_looking_avatar_is_not_aged_twice() -> String:
	var old := _person("old", "medical_male_03")
	var young := _person("young", "medical_male_01")
	var look: float = CharacterAge.LOOKS["medical_male_03"][0]
	var at := old.age.life_at(look)
	var more := old.age.life_at(60.0)
	var other := young.age.life_at(60.0)
	old.free()
	young.free()
	if absf(at.y) + absf(at.z) > 0.001:
		return "at their own age nothing is added, but %s" % at
	return "" if more.y < other.y and more.z < other.z else "both get the same lines on top"

func test_live_change_glides() -> String:
	var c := _person("glider", "medical_female_01", 0.5)
	if absf(c.age.years - 28.6) > 0.5:
		return "half an hour makes %.1f years" % c.age.years
	c.agent["since"] = Store.now_ms() - 24.0 * 3600000.0
	c.age.read()
	var before := c.age.years
	var out := ""
	for i in 400:
		c.age.advance(0.1, true)
		if c.age.years < before or c.age.years - before > 1.0:
			out = "from %.2f to %.2f within a tenth of a second" % [before, c.age.years]
			break
		before = c.age.years
	if out == "" and absf(before - 59.0) > 1.0:
		out = "a day makes %.1f years" % before
	if out == "" and (c.age.pace >= 1.0 or c.age.stride >= 1.0 or c.age.stoop <= 0.0):
		out = "moves like the young"
	c.free()
	return out

func test_without_ageing_everybody_stays_as_drawn() -> String:
	Settings.aging = false
	var c := _person("timeless", "medical_male_01", 400.0)
	var life := _life(c)
	Settings.aging = true
	c.free()
	return "" if absf(life.x) + absf(life.y) + absf(life.z) < 0.001 else "%s" % life

func test_glasses_come_with_the_years() -> String:
	var wearers := 0
	var out := ""
	for i in 30:
		var c := _person("reader %d" % i, "medical_male_01", 0.1)
		if c.age.glasses():
			out = "glasses to read with at %.0f" % c.age.years
		c.agent["since"] = Store.now_ms() - 170.0 * 3600000.0
		c.age.read()
		c.age.advance(0.1, false)
		wearers += 1 if c.age.glasses() else 0
		c.free()
	if out == "" and (wearers < 10 or wearers > 26):
		out = "%d of 30 wear glasses" % wearers
	var own := _person("has a pair", "business_female_02", 170.0)
	if out == "" and own.age.glasses():
		out = "two pairs of glasses on one nose"
	own.free()
	return out

func test_age_shows_in_speech() -> String:
	var before := 1.0
	for y in range(22, 85):
		var p := People.pace_at(y)
		if p > before or p < 0.8:
			return "%.2f at %d" % [p, y]
		before = p
	return "" if before < 0.9 and People.pace_at(30.0) == 1.0 else "%.2f at the end" % before
