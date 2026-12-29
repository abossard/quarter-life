extends "dev_stage.gd"
## Every agent state at its own desk, seen from where a visitor would stand.

const STATES: Array[String] = ["working", "needs_input", "idle", "done", "errored", "limit_reached", "unknown"]
const CAST: Array[String] = ["medical_female_02", "construction_male_03", "business_male_06", "medical_male_03", "pilot_female_01", "wood_male_01", "security_male_01"]
const NAMES: Array[String] = ["planner", "deploy", "reviewer", "writer", "contrast", "paper", "notes"]
const STEP := 4.5

var people: Array[Character] = []
var _you := Camera3D.new()       ## the harness puts its own camera only after the act

func build() -> void:
	add_child(_you)
	await CharacterFactory.preload_for(CAST)
	for i in STATES.size():
		var x := i * STEP
		spot(Vector3(x + 2.2, 3.4, 2.8), Vector3(x + 0.2, 1.0, 0.6), Palette.TORCH if i % 2 else Color("#FFD9A8"), 7.0, 38.0)
		spot(Vector3(x - 2.2, 3.0, 3.0), Vector3(x + 0.2, 1.1, 0.6), Palette.MOON, 5.0, 38.0, false)
		people.append(seated(CAST[i], "unknown", at(x), NAMES[i]))
	await frames(20)
	for i in STATES.size():
		people[i].apply({"name": NAMES[i], "state": STATES[i], "avatar": CAST[i]})
	await frames(200)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in STATES.size():
		var x := i * STEP
		var standing := STATES[i] in ["needs_input", "done"]
		var from := Vector3(x + 1.0, 1.6, 3.4) if standing else Vector3(x - 1.7, 1.45, -0.35) if STATES[i] != "errored" else Vector3(x - 0.9, 1.5, -0.3)
		out.append({"name": STATES[i], "from": from, "look": Vector3(x + (0.6 if standing or STATES[i] == "errored" else 0.05), 1.2 if standing or STATES[i] == "errored" else 1.0, 0.7), "fov": 48.0, "do": func() -> void: await _act(people[i], from)})
	return out

## Standing people are caught in the act that their state is known by.
func _act(c: Character, from: Vector3) -> void:
	_you.position = from
	_you.make_current()
	await frames(20)
	var acts: Array = {"needs_input": [&"wave_a", &"wave_b"], "errored": [&"shake_arms"]}.get(c.state, [])
	while not acts.is_empty() and not c.mixer.base_clip in acts:
		await frames(1)
	if not acts.is_empty():
		await frames(30)
