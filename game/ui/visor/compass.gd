extends "res://ui/visor/mark.gd"
## The strip at the top: where you look, and in which direction someone waits for you.

const WIDTH := 640.0
const SPAN := 200.0        ## degrees that fit on the strip
const POINTS := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

var _people: Array[Dictionary] = []   ## {window, name, state, at: Vector3}
var _age := 1.0

func _ready() -> void:
	Bus.agent_changed.connect(func(_w: String, _a: Dictionary, _s: String) -> void: _age = 1.0)

func _process(delta: float) -> void:
	_age += delta
	if _age > 0.3:
		_age = 0.0
		_find()
	queue_redraw()

func waiting() -> Array[Dictionary]:
	return _people

func _find() -> void:
	_people.clear()
	for w in Store.agents():
		var a: Dictionary = w["agent"]
		if not a.get("needs_you", false) and a.get("state", "") != "needs_input":
			continue
		var place: Variant = hud.place_of(w["id"])
		if place != null:
			_people.append({"window": w["id"], "name": Store.name_of(w["id"]), "state": a.get("state", ""), "at": place})
	if hud.player:
		var me := hud.player.global_position
		_people.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return me.distance_squared_to(a["at"]) < me.distance_squared_to(b["at"]))

func _draw() -> void:
	if hud.player == null:
		return
	var c := Vector2(size.x / 2.0, 40.0)
	var half := WIDTH / 2.0
	var heading := fposmod(-rad_to_deg(hud.player.yaw), 360.0)
	draw_rect(Rect2(c.x - half, c.y - 22, WIDTH, 34), Color(0.02, 0.015, 0.01, 0.34))
	draw_line(c + Vector2(-half, 13), c + Vector2(half, 13), Glass.FAINT, 1.5, true)
	var first := int(ceilf((heading - SPAN / 2) / 15.0)) * 15
	for deg in range(first, first + int(SPAN) + 1, 15):
		var off := (deg - heading) / SPAN * WIDTH
		if absf(off) > half - 6:
			continue
		var a := _edge(off / half)
		var name: String = POINTS.get(posmod(deg, 360), "")
		if name != "":
			var big := name.length() == 1
			Glass.text(self, Glass.RAJ_BOLD if big else Glass.RAJ, c + Vector2(off - 24, 4 if big else 3), name, 27 if big else 19, Glass.fade(Glass.ORANGE if big else Glass.DIM, a), Glass.CENTER, 48)
		else:
			draw_line(c + Vector2(off, 13), c + Vector2(off, 5), Glass.fade(Glass.DIM, a), 1.5, true)
	var tip := c + Vector2(0, 17)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-6, 8), tip + Vector2(6, 8)]), Glass.ORANGE)
	for i in range(_people.size() - 1, -1, -1):
		_pip(_people[i], c, half, heading, i == 0)

func _edge(x: float) -> float:
	return 1.0 - smoothstep(0.7, 1.0, absf(x))

func _pip(p: Dictionary, c: Vector2, half: float, heading: float, nearest: bool) -> void:
	var d: Vector3 = p["at"] - hud.player.global_position
	var bearing := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	var off := wrapf(bearing - heading, -180.0, 180.0) / SPAN * WIDTH
	var beyond := absf(off) > half - 14
	off = clampf(off, -half + 14, half - 14)
	var color := Palette.state_color(p["state"])
	var beat := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.007)
	var at := c + Vector2(off, -8)
	if beyond:
		var s := signf(off)
		draw_colored_polygon(PackedVector2Array([at + Vector2(12 * s, 3), at + Vector2(-4 * s, -9), at + Vector2(-4 * s, 15)]), Glass.fade(color, beat))
	else:
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -11), at + Vector2(9, 0), at + Vector2(0, 11), at + Vector2(-9, 0)]), Color(0, 0, 0, 0.6))
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9), at + Vector2(7, 0), at + Vector2(0, 9), at + Vector2(-7, 0)]), Glass.fade(color, beat))
	if not nearest:
		return
	var word := {"needs_input": "NEEDS YOU", "errored": "HIT AN ERROR"}.get(p["state"], "WANTS YOU") as String
	var line := "%s %s" % [Glass.fit(Glass.RAJ_BOLD, str(p["name"]).to_upper(), 22, 200), word]
	var dist := "%d m" % roundi(Vector2(d.x, d.z).length())
	var floors := roundi(d.y / Level.FLOOR_HEIGHT)
	if floors != 0:
		dist += "  %s %d %s" % ["UP" if floors > 0 else "DOWN", absi(floors), "FLOOR" if absi(floors) == 1 else "FLOORS"]
	var w := Glass.measure(Glass.RAJ_BOLD, line, 22) + 16 + Glass.measure(Glass.RAJ, dist, 22)
	var x := c.x - w / 2.0
	Glass.text(self, Glass.RAJ_BOLD, Vector2(x, c.y + 50), line, 22, color)
	Glass.text(self, Glass.RAJ, Vector2(x + w - Glass.measure(Glass.RAJ, dist, 22), c.y + 50), dist, 22, Glass.DIM)
