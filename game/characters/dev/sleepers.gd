extends "dev_stage.gd"
## Four ways to sleep at a real workstation, each from three sides, and one of them waking up.
## arms_left, back_close, … are single pictures; up_0 to up_8 are what happens when work comes to a sleeper.

const CAST := {"arms": "wood_male_01", "cheek": "female_adult_05", "back": "male_adult_12", "chest": "medical_female_01"}
const GAP := 4.0
const VIEWS := {"left": [Vector3(-1.45, 1.35, 0.0), Vector3(0, 0.95, 0.15)], "right": [Vector3(1.05, 1.42, -0.62), Vector3(0, 0.98, 0.18)],
	"back": [Vector3(0.75, 1.80, 1.75), Vector3(0, 0.90, 0.10)], "close": [Vector3(-0.85, 1.22, -0.18), Vector3(0, 1.02, 0.12)]}

const UP := [0.0, 0.12, 0.25, 0.45, 0.8, 2.2, 4.2, 6.0, 11.0]      ## seconds since the work came

var _people := {}

func build() -> void:
	Settings.aging = false
	for pose: String in CharacterSleep.POSES:
		if not _wanted(pose):
			continue
		var x: float = CharacterSleep.POSES.find(pose) * GAP
		spot(Vector3(x + 1.6, 2.6, -1.8), Vector3(x, 0.9, 0.2), Color("#FFE2BE"), 7.0, 45.0)
		spot(Vector3(x - 1.8, 2.4, 1.9), Vector3(x, 0.9, 0.2), Palette.MOON, 7.0, 45.0)
		var c := seated(CAST[pose], "unknown", at(x), " ")
		c.behaviour.interrupt()
		c.rig.typing_goal = 0.0
		_people[pose] = c
	await frames(20)
	for pose: String in _people:
		var c: Character = _people[pose]
		c.fall_asleep(true)
		c.sleep.pose = pose
	await frames(20)

## Four stations are a lot to draw: only those that somebody asks for.
func _wanted(pose: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			return pose + "_" in a or pose == "arms" and "up_" in a
	return true

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pose: String in CharacterSleep.POSES:
		var x: float = CharacterSleep.POSES.find(pose) * GAP
		for v: String in VIEWS:
			out.append({"name": "%s_%s" % [pose, v], "from": VIEWS[v][0] + Vector3(x, 0, 0), "look": VIEWS[v][1] + Vector3(x, 0, 0), "fov": 45.0, "wait": 3})
	for i in UP.size():
		out.append({"name": "up_%d" % i, "from": Vector3(-1.55, 1.45, -0.45), "look": Vector3(0, 1.0, 0.2), "fov": 45.0, "wait": 1, "do": _wake.bind(i)})
	return out

func _wake(i: int) -> void:
	var c: Character = _people["arms"]
	if i == 0:
		return
	if i == 1:
		c.apply({"name": " ", "state": "working"})
	await frames(int((UP[i] - UP[i - 1]) * 30.0) - 2)
