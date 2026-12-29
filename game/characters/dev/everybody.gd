extends "dev_stage.gd"
## The whole cast with badge and headgear, six at a time: full length from the front and from behind, and as portraits.
## Shots: front_1 … front_6, back_1 …, face_1 … Only the six in the picture are loaded. --years=75 makes everybody that old.

const PER := 6
const STEP := 0.92
## A harness for each, so that every piece of headgear is seen on many heads.
const HARNESS: Array[String] = ["claude-code", "codex", "gemini-cli", "cursor-agent", "vibe", "opencode", "crush", "aider", "copilot", "cline", "kiro", "amp", "droid", "goose", "qwen", "qoder", "some-new-one"]

var _page := -1
var _people: Array[Character] = []
var _eye := Marker3D.new()

func build() -> void:
	add_child(_eye)
	spot(Vector3(2.6, 3.4, -4.0), Vector3(0, 1.1, 0), Color("#FFD9A8"), 13.0, 50.0)
	spot(Vector3(-4.2, 2.8, -3.2), Vector3(0, 1.1, 0), Palette.MOON, 9.0, 50.0, false)
	spot(Vector3(0.5, 3.6, 3.6), Vector3(0, 1.2, 0), Palette.MOON, 10.0, 55.0, false)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in ceili(Cast.roster().size() / float(PER)):
		out.append({"name": "front_%d" % (i + 1), "from": Vector3(0, 1.35, -4.6), "look": Vector3(0, 0.93, 0), "fov": 36.0, "wait": 3, "do": _show.bind(i, 0.0)})
		out.append({"name": "back_%d" % (i + 1), "from": Vector3(0, 1.35, -4.6), "look": Vector3(0, 0.93, 0), "fov": 36.0, "wait": 3, "do": _show.bind(i, 2.6)})
		out.append({"name": "face_%d" % (i + 1), "from": Vector3(0, 1.52, -2.15), "look": Vector3(0, 1.44, 0), "fov": 25.5, "wait": 3, "do": _show.bind(i, 0.0, 0.34)})
		out.append({"name": "side_%d" % (i + 1), "from": Vector3(0, 1.52, -2.15), "look": Vector3(0, 1.44, 0), "fov": 25.5, "wait": 3, "do": _show.bind(i, 0.9, 0.34)})
	return out

## When the session of somebody of that age began.
static func _since(years: float) -> float:
	return Store.now_ms() - (exp((years - People.YOUNGEST) / 9.5) - 1.0) / 2.0 * 3600000.0

func _show(page: int, turned: float, step := STEP) -> void:
	if page != _page:
		_page = page
		for c in _people:
			c.queue_free()
		_people.clear()
		var cast := Cast.roster().slice(page * PER, page * PER + PER)
		for i in cast.size():
			var c := CharacterFactory.create({"id": "e%d" % (page * PER + i), "agent": {"name": ["builder", "reviewer", "deploy", "planner", "tests", "docs-writer"][i], "state": "idle", "avatar": cast[i]["id"], "since": _since(float(Net.user_arg("years"))) if Net.user_arg("years") != "" else 0.0,
				"harness": HARNESS[(page * PER + i) % HARNESS.size()], "parent": "e%d" % (page * PER) if i in [1, 2] else ""}})
			c.position.x = i * step
			add_child(c)
			_people.append(c)
	_eye.position = Vector3(0, 1.5, -2.2)
	for i in _people.size():
		var c := _people[i]
		c.behaviour.interrupt()
		c.global_transform = at((2.5 - i) * step, 0.0, turned)
		c.look_at_node(_eye if turned == 0.0 else null)
	await frames(30)
