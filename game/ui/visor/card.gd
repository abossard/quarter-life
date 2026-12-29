extends "res://ui/visor/mark.gd"
## Who or what you look at: brackets around it, a line, and a card with what TUIOS knows.

const WIDTH := 440.0

var _target := {"kind": ""}
var _shown := 0.0
var _age := 0.0
var _spot := Vector2.ZERO      ## smoothed place of the head on the canvas
var _half := 40.0
var _fresh := true

func _ready() -> void:
	Bus.focus_changed.connect(_on_focus)

func _on_focus(t: Dictionary) -> void:
	if t["kind"] == "":
		return
	if t.get("node") != _target.get("node"):
		_age = 0.0
		_fresh = true
	_target = t

func _process(delta: float) -> void:
	var on: bool = hud.target["kind"] != "" and hud.shows_card()
	_shown = move_toward(_shown, 1.0 if on else 0.0, delta * (6.0 if on else 4.5))
	_age += delta
	if _shown > 0.0:
		_track(delta)
	queue_redraw()

func _track(delta: float) -> void:
	var node := _target.get("node") as Node3D
	if not is_instance_valid(node):
		return
	var at := node.global_position + Vector3.UP * 0.3
	var radius := 0.24
	if node is Character:
		at = (node as Character).head_position()
		radius = 0.19
	elif node is Workstation and (node as Workstation).screen:
		at = (node as Workstation).screen.global_position
		radius = 0.3
	var p := project(at)
	var cam := get_viewport().get_camera_3d()
	if cam == null or p.x < 0.0:
		return
	var px := radius / maxf(cam.global_position.distance_to(at), 0.3) * size.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	if _fresh:
		_fresh = false
		_spot = p
		_half = px * 2.2
	_spot = _spot.lerp(p, 1.0 - exp(-24.0 * delta))
	_half = lerpf(_half, clampf(px, 18.0, 190.0), 1.0 - exp(-12.0 * delta))

func _draw() -> void:
	if _shown <= 0.0 or not is_instance_valid(_target.get("node")):
		return
	var a := smoothstep(0.0, 1.0, _shown)
	var window: String = _target.get("window", "")
	var agent := Store.agent(window)
	var color := Palette.state_color(agent["state"]) if not agent.is_empty() else Glass.ORANGE
	_brackets(color, a)
	var at := _card_place()
	if window == "":
		_thing(at, a)
	elif agent.is_empty():
		_machine(at, a, Store.window(window))
	else:
		_person(at, a, Store.window(window), agent, color)

## Beside the target, on the side with more room, and always whole on the screen.
func _card_place() -> Vector2:
	var x := maxf(size.x / 2.0 + 150.0, _spot.x + _half + 70.0)
	x = minf(x, size.x - WIDTH - 60.0)
	if x < _spot.x + _half + 24.0:
		x = maxf(_spot.x - _half - 70.0 - WIDTH, 60.0)
	return Vector2(x, clampf(_spot.y - 96.0, 120.0, size.y - 470.0)).round()

func _brackets(color: Color, a: float) -> void:
	var h := _half * (1.0 + 0.5 * (1.0 - a))
	var arm := maxf(h * 0.36, 9.0)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var corner := _spot + s * h
		var pts := PackedVector2Array([corner - Vector2(s.x * arm, 0), corner, corner - Vector2(0, s.y * arm)])
		draw_polyline(pts, Color(0, 0, 0, 0.5 * a), 5.0, true)
		draw_polyline(pts, Glass.fade(color, a), 2.2, true)

func _leader(card: Rect2, color: Color, a: float) -> void:
	var right := card.position.x > _spot.x
	var start := _spot + Vector2(_half if right else -_half, 0)
	var end := Vector2(card.position.x if right else card.end.x, card.position.y + 30)
	var knee := Vector2(end.x - 26.0 if right else end.x + 26.0, end.y)
	var pts := PackedVector2Array([start, start.lerp(knee, a), start.lerp(knee, a).lerp(end, a)])
	draw_polyline(pts, Color(0, 0, 0, 0.45 * a), 4.0, true)
	draw_polyline(pts, Glass.fade(color, 0.85 * a), 1.6, true)
	draw_circle(start, 3.0, Glass.fade(color, a), true, -1.0, true)

func _plate(at: Vector2, height: float, color: Color, a: float) -> void:
	var r := Rect2(at, Vector2(WIDTH, height))
	_leader(r, color, a)
	Glass.plate(self, r, 18, Color(0.024, 0.020, 0.018, 0.74 * a), Glass.fade(Glass.FAINT, a), 1.5)
	draw_rect(Rect2(at, Vector2(5, height - 18)), Glass.fade(color, a))

func _person(at: Vector2, a: float, w: Dictionary, agent: Dictionary, color: Color) -> void:
	var prompt: Dictionary = Store.prompts.get(w["id"], {})
	var now := Glass.one_line(str(agent.get("now", "")))
	var message := Glass.one_line(str(agent.get("message", "")))
	var h := 158.0
	if not prompt.is_empty():
		h += 66.0
	elif now != "" or message != "":
		h += 12.0 + (25.0 if now != "" else 0.0) + (27.0 if message != "" else 0.0)
	_plate(at, h, color, a)
	var x := at.x + 24
	var inner := WIDTH - 44
	var state := Palette.state_label(agent.get("state", ""))
	var since := Glass.ago(float(agent.get("state_since", 0)))
	var tag := state + ("  " + since if since != "" else "")
	var tag_w := Glass.measure(Glass.RAJ_BOLD, tag, 22) + 22
	var o := Glass.fade(Glass.ORANGE, a)
	var dim := Glass.fade(Glass.DIM, a)
	Glass.text(self, Glass.RAJ_BOLD, Vector2(x, at.y + 42), Glass.fit(Glass.RAJ_BOLD, _target["title"].to_upper(), 38, inner - tag_w - 14), 38, o)
	var chip := Rect2(at.x + WIDTH - 20 - tag_w, at.y + 17, tag_w, 28)
	Glass.plate(self, chip, 7, Glass.fade(color, 0.20 * a), Glass.fade(color, 0.9 * a), 1.4)
	draw_string(Glass.RAJ_BOLD, chip.position + Vector2(0, 21), tag, Glass.CENTER, tag_w, 22, Glass.fade(color.lerp(Color.WHITE, 0.25), a))
	var who := str(agent.get("harness_label", agent.get("harness", "")))
	if str(agent.get("model", "")) != "":
		who += "  ·  " + str(agent["model"])
	who += "  ·  " + _bay(w)
	Glass.text(self, Glass.RAJ, Vector2(x, at.y + 68), Glass.fit(Glass.RAJ, who, 21, inner), 21, dim)
	var y := at.y + 82
	draw_line(Vector2(x, y), Vector2(at.x + WIDTH - 20, y), Glass.fade(Glass.FAINT, a), 1.0)
	if not prompt.is_empty():
		var amber := Palette.state_color("needs_input")
		var beat := 0.7 + 0.3 * sin(_age * 6.0)
		Glass.stripes(self, Rect2(x, y + 10, inner, 7), Glass.fade(amber, 0.8 * a * beat), 16)
		var ask := "WANTS AN ANSWER" if prompt.get("can_answer", true) else "WAITS AT ITS OWN SCREEN"
		Glass.text(self, Glass.RAJ_BOLD, Vector2(x, y + 40), ask, 22, Glass.fade(amber, a))
		Glass.text(self, Glass.MONO, Vector2(x, y + 64), Glass.fit(Glass.MONO, str(prompt.get("summary", "")), 18, inner), 18, Glass.fade(Glass.PALE, a))
		y += 78
	elif now != "" or message != "":
		y += 4
		if now != "":
			y += 25
			Glass.text(self, Glass.MONO, Vector2(x, y - 1), Glass.fit(Glass.MONO, now, 18, inner), 18, Glass.fade(Glass.PALE, a))
		if message != "":
			y += 27
			Glass.text(self, Glass.RAJ, Vector2(x, y - 2), Glass.fit(Glass.RAJ, message, 24, inner), 24, Glass.fade(Glass.PALE, 0.92 * a))
		y += 8
	y += 26
	_gauge(Vector2(x, y), inner, int(agent.get("context_percent", -1)), a)
	y += 32
	var cx := x
	var subs: Array = agent.get("subagents", [])
	for cell: Array in [["QUEUE", int(agent.get("queued", 0))], ["UNREAD MAIL", int(agent.get("unread", 0))], ["DRONES", subs.size()]]:
		var live: bool = cell[1] > 0
		var n := str(cell[1])
		Glass.text(self, Glass.RAJ_BOLD, Vector2(cx, y), n, 27, o if live else Glass.fade(Glass.DIM, a * 0.62))
		var nw := Glass.measure(Glass.RAJ_BOLD, n, 27) + 7
		Glass.text(self, Glass.RAJ, Vector2(cx + nw, y - 1), cell[0], 20, dim if live else Glass.fade(Glass.DIM, a * 0.62))
		cx += nw + Glass.measure(Glass.RAJ, cell[0], 20) + 26

func _bay(w: Dictionary) -> String:
	var s := Store.session(w.get("session", ""))
	var n := int(w.get("workspace", 1))
	for ws: Dictionary in s.get("workspaces", []):
		if int(ws.get("n", 0)) == n and str(ws.get("name", "")) != "":
			return "Bay %d %s" % [n, ws["name"]]
	return "Bay %d" % n

func _gauge(at: Vector2, width: float, percent: int, a: float) -> void:
	Glass.text(self, Glass.RAJ, at, "CONTEXT", 20, Glass.fade(Glass.DIM, a))
	var label := "%d%%" % percent if percent >= 0 else "NOT REPORTED"
	var lw := Glass.measure(Glass.RAJ_BOLD, label, 23)
	var x := at.x + 82
	if percent < 0:
		Glass.text(self, Glass.RAJ, Vector2(x, at.y), label, 20, Glass.fade(Glass.DIM, a * 0.7))
		return
	var color := Glass.ORANGE
	if percent >= 90:
		color = Glass.RED
	elif percent >= 75:
		color = Palette.state_color("needs_input").lerp(Glass.RED, 0.3)
	var bar := width - 82 - lw - 14
	const CELLS := 24
	var full := percent / 100.0 * CELLS * smoothstep(0.05, 0.55, _age)
	var cell := bar / CELLS
	for i in CELLS:
		var on := clampf(full - i, 0.0, 1.0)
		var r := Rect2(x + i * cell, at.y - 14, cell - 3.0, 14)
		draw_rect(r, Glass.fade(Glass.FAINT, a * 0.7))
		if on > 0.0:
			draw_rect(Rect2(r.position, Vector2(r.size.x * on, r.size.y)), Glass.fade(color, a))
	Glass.text(self, Glass.RAJ_BOLD, Vector2(at.x + width - lw, at.y + 1), label, 23, Glass.fade(color, a))

func _machine(at: Vector2, a: float, w: Dictionary) -> void:
	_plate(at, 116, Glass.ORANGE, a)
	var x := at.x + 24
	var running: bool = w.get("kind", "") == "process"
	Glass.text(self, Glass.RAJ_BOLD, Vector2(x, at.y + 40), Glass.fit(Glass.RAJ_BOLD, str(w.get("title", "")).to_upper(), 34, WIDTH - 44), 34, Glass.fade(Glass.ORANGE, a))
	var line := "MACHINE  ·  " + str(_running(w).get("name", "")) + " runs here" if running else "NOBODY AT THIS DESK  ·  shell at its prompt"
	Glass.text(self, Glass.RAJ, Vector2(x, at.y + 68), Glass.fit(Glass.RAJ, line, 22, WIDTH - 44), 22, Glass.fade(Glass.PALE, a))
	Glass.text(self, Glass.MONO, Vector2(x, at.y + 96), Glass.fit(Glass.MONO, str(w.get("cwd", "")), 17, WIDTH - 44), 17, Glass.fade(Glass.DIM, a))

func _thing(at: Vector2, a: float) -> void:
	var s := str(_target["title"]).to_upper()
	Glass.text(self, Glass.RAJ_BOLD, Vector2(size.x / 2.0 - 300, size.y / 2.0 + 62), Glass.fit(Glass.RAJ_BOLD, s, 26, 600), 26, Glass.fade(Glass.ORANGE, a), Glass.CENTER, 600)

## The program in a window. TUIOS may say null.
static func _running(w: Dictionary) -> Dictionary:
	var p: Variant = w.get("process")
	return p if p is Dictionary else {}
