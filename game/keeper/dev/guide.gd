extends Node3D
## The brass drone that shows the way, on the galleries of a keep with empty rooms.
## tools/shot.sh res://keeper/dev/guide.gd OUT [--only=gallery,stairs]

class Eyes extends "res://director/ears.gd":
	var body := Node3D.new()
	func node() -> Node3D: return body

class Nobody extends Director:
	func _init() -> void:
		ears = Eyes.new()

var level := Level.new()
var guide := Guide.new()
var _who := Nobody.new()
var _done := false

func _ready() -> void:
	get_viewport().disable_3d = true
	Settings.quality = 1
	Store.manager = {"mode": "builtin", "name": "Odile Marchetti"}
	var rooms := []
	for i in 5:
		rooms.append({"id": "s%d" % i, "name": ["castle-api", "frontend", "docs", "infra", "research"][i], "label": ["Castle API", "Frontend", "Docs", "Infra", "Research"][i], "space": "" if i < 4 else "Upstairs", "accent": ["#4FC3F7", "#FF6FA8", "#9CCC65", "#FFB74D", "#B388FF"][i], "rank": i, "windows": []})
	Store.apply_world({"rev": 1, "sessions": rooms})
	add_child(level)
	await level.build()
	add_child(_who.ears.body)
	guide.level = level
	guide.director = _who
	add_child(guide)
	get_viewport().disable_3d = false
	_done = true

func ready_for_shot() -> bool:
	return _done

func _stand(at: Vector3) -> void:
	_who.ears.body.global_position = at + Vector3(0, 1.65, 0)

## Walks behind the drone for so many metres, or up to a height, without drawing.
func _walk(shot: Dictionary, to: String, metres: float, height: float, back: float, side: float) -> void:
	RenderingServer.render_loop_enabled = false
	_stand(Vector3(0, 0, 14.5))
	Bus.guide_requested.emit(to, "")
	while guide.phase == "walk" and guide._at < metres and Guide.point_at(guide.path, guide._at).y < height:
		_stand(Guide.point_at(guide.path, guide._at + 0.045))
		await get_tree().physics_frame
	for i in 40:
		await get_tree().physics_frame
	var on: Vector3 = guide.drone.global_position - _who.ears.body.global_position
	on.y = 0.0
	on = on.normalized()
	shot["from"] = _who.ears.body.global_position - on * back + on.cross(Vector3.UP) * side
	shot["look"] = guide.drone.global_position - Vector3(0, 0.45, 0)
	RenderingServer.render_loop_enabled = true

func shots() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for s: Array in [["gallery", "s1", 6.0, 99.0, 0.9, 0.5, 74.0], ["close", "s1", 6.0, 99.0, -2.6, 0.25, 40.0], ["stairs", "s4", 90.0, 1.6, 0.0, 0.0, 86.0]]:
		var shot := {"name": s[0], "fov": s[6], "wait": 4}
		shot["do"] = _walk.bind(shot, s[1], s[2], s[3], s[4], s[5])
		list.append(shot)
	return list
