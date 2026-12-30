extends "res://ui/visor/mark.gd"
## Who or what you look at: brackets around it, a line, and a card with what TUIOS knows.

const WIDTH := 440.0
const TOP := 10.0
const WORD_WIDE := 92.0         ## the sign and the word before what a row of work says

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
	var agent := Words.own(window) if window != "" else {}
	var state := Glass.shown_state(agent)
	var color := Glass.state_color(state) if not agent.is_empty() else Glass.ORANGE
	_brackets(color, a)
	if window == "":
		_thing(a)
		return
	var rows := _person(window, agent, state) if not agent.is_empty() else _machine(Store.window(window))
	var at := _card_place(_fit_rows(rows))
	_plate(at, _height(rows), color, a)
	var y := at.y + TOP
	for r in rows:
		(r["draw"] as Callable).call(Vector2(at.x + 24, y), width() - 44.0, a)
		y += float(r["h"])

func width() -> float:
	return clampf(size.x / 2.0 - 60.0, 300.0, WIDTH)

func _height(rows: Array[Dictionary]) -> float:
	return rows.reduce(func(sum: float, r: Dictionary) -> float: return sum + float(r["h"]), TOP + 14.0)

## Leaves out the least important rows until the card fits between the compass and the keys.
func _fit_rows(rows: Array[Dictionary]) -> float:
	var room := size.y - _top() - maxf(hud.hints.height(), 60.0) - 16.0
	while _height(rows) > room and rows.size() > 2:
		var least := 0
		for i in rows.size():
			if rows[i]["rank"] < rows[least]["rank"]:
				least = i
		if rows[least]["rank"] >= 9:
			break
		rows.remove_at(least)
	return _height(rows)

func _top() -> float:
	return 120.0 if not tight() else 98.0

## Beside the target, on the side with more room, and always whole on the screen.
func _card_place(height: float) -> Vector2:
	var edge := 60.0 if not tight() else 18.0
	var x := maxf(size.x / 2.0 + (150.0 if not tight() else 50.0), _spot.x + _half + 70.0)
	x = minf(x, size.x - width() - edge)
	if x < _spot.x + _half + 24.0:
		x = maxf(_spot.x - _half - 70.0 - width(), edge)
	return Vector2(x, clampf(_spot.y - 96.0, _top(), maxf(size.y - maxf(hud.hints.height(), 60.0) - 16.0 - height, _top()))).round()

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
	var r := Rect2(at, Vector2(width(), height))
	_leader(r, color, a)
	Glass.plate(self, r, 18, Color(0.024, 0.020, 0.018, 0.74 * a), Glass.fade(Glass.FAINT, a), 1.5)
	draw_rect(Rect2(at, Vector2(5, height - 18)), Glass.fade(color, a))

static func _row(rank: int, h: float, draw_it: Callable) -> Dictionary:
	return {"rank": rank, "h": h, "draw": draw_it}

## The rows of a person. The rank says which ones stay when there is little room; nine and more always do.
func _person(window: String, agent: Dictionary, state: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var since := Glass.ago(float(agent.get("state_since", 0)))
	var head := name_beside(_target["title"], Glass.state_label(state), since, width() - 44.0)
	out.append(_row(10, 38, _name_row.bind(head, state)))
	if head["below"]:
		out.append(_row(10, 34, _state_row.bind(head["tag"], state)))
	out.append(_row(10, 27, _real_row.bind(window)))
	var life := PackedStringArray([str(agent.get("pronouns", "")), Words.age(agent), Words.served(agent)])
	var said := "  ·  ".join(Array(life).filter(func(s: String) -> bool: return s != ""))
	if said != "":
		out.append(_row(4, 25, _line_row.bind(said, Glass.DIM)))
	if window == "manager":
		out.append(_row(6, 25, _line_row.bind(_office_line(agent), Glass.DIM)))
	else:
		var with := PackedStringArray([str(agent.get("harness_label", agent.get("harness", ""))), str(agent.get("model", "")), _bay(Store.window(window))])
		out.append(_row(5, 25, _line_row.bind("  ·  ".join(Array(with).filter(func(s: String) -> bool: return s != "")), Glass.DIM)))
	if state == "asleep":
		out.append(_row(8, 27, _line_row.bind("Asleep. %s, and %s up." % ["Write" if Store.is_recorded() else "Speak", "they wake" if Words.possessive(agent) == "their" else {"her": "she wakes", "his": "he wakes"}[Words.possessive(agent)]], Glass.ASLEEP)))
	out.append(_row(3, 14, _rule_row))
	var prompt: Dictionary = Store.prompts.get(window, {})
	var now := Glass.one_line(str(agent.get("now", "")))
	var message := Glass.one_line(str(agent.get("message", agent.get("detail", ""))))
	if not prompt.is_empty():
		out.append(_row(9, 68, _prompt_row.bind(prompt)))
	elif now != "" or message != "":
		if now != "":
			out.append(_row(8, 26, _mono_row.bind(now)))
		if message != "":
			out.append(_row(7, 30, _message_row.bind(message)))
	for w in Words.work_of(window):
		out.append(_work(w))
	if int(agent.get("context_percent", -1)) >= 0:
		out.append(_row(6, 34, _gauge_row.bind(int(agent["context_percent"]))))
	if window != "manager":
		out.append(_row(2, 32, _counts_row.bind(agent)))
	return out

## A name is never cut to make room for the state. It gets a little smaller, then the state says no time, and then the
## state goes into a row of its own.
static func name_beside(title: String, label: String, since: String, inner: float) -> Dictionary:
	title = title.to_upper()
	var full := 38 if inner > 360.0 else 31
	var least := 30 if inner > 360.0 else 24
	var tags := [label + "  " + since, label] if since != "" else [label]
	for tag: String in tags:
		for px in range(full, least - 1, -1):
			if Glass.measure(Glass.RAJ_BOLD, title, px) <= inner - _chip_width(tag) - 12:
				return {"title": title, "px": px, "tag": tag, "below": false}
	var alone := full
	while alone > least and Glass.measure(Glass.RAJ_BOLD, title, alone) > inner:
		alone -= 1
	return {"title": Glass.fit(Glass.RAJ_BOLD, title, alone, inner), "px": alone, "tag": tags[0], "below": true}

static func _chip_width(tag: String) -> float:
	return Glass.measure(Glass.RAJ_BOLD, tag, 22) + 48

func _name_row(at: Vector2, inner: float, a: float, head: Dictionary, state: String) -> void:
	Glass.text(self, Glass.RAJ_BOLD, at + Vector2(0, 30), head["title"], head["px"], Glass.fade(Glass.ORANGE, a))
	if not head["below"]:
		_chip(at + Vector2(inner - _chip_width(head["tag"]), 5), a, head["tag"], state)

func _state_row(at: Vector2, _inner: float, a: float, tag: String, state: String) -> void:
	_chip(at + Vector2(0, 2), a, tag, state)

func _chip(at: Vector2, a: float, tag: String, state: String) -> void:
	var color := Glass.state_color(state)
	var chip := Rect2(at, Vector2(_chip_width(tag), 28))
	Glass.plate(self, chip, 7, Glass.fade(color, 0.20 * a), Glass.fade(color, 0.9 * a), 1.4)
	var light := color.lerp(Color.WHITE, 0.25)
	Glass.state_mark(self, chip.position + Vector2(18, 14), 8.5, state, Glass.fade(light, a))
	draw_string(Glass.RAJ_BOLD, chip.position + Vector2(33, 21), tag, Glass.LEFT, -1, 22, Glass.fade(light, a))

## The title, and next to it always the name that TUIOS knows, as it is written there.
func _real_row(at: Vector2, inner: float, a: float, window: String) -> void:
	var title := Words.title_of(window)
	var real := Store.real_name_of(window) if window != "manager" else "manager"
	var real_w := minf(Glass.measure(Glass.MONO, real, 17), inner * 0.5) + 16
	var x := at.x
	if title != "":
		title = Glass.fit(Glass.RAJ_BOLD, title, 23, inner - real_w - 12)
		Glass.text(self, Glass.RAJ_BOLD, at + Vector2(0, 21), title, 23, Glass.fade(Glass.PALE, a))
		x += Glass.measure(Glass.RAJ_BOLD, title, 23) + 12
	Glass.plate(self, Rect2(x, at.y + 3, real_w, 23), 5, Color(0, 0, 0, 0.35 * a), Glass.fade(Glass.FAINT, a), 1.0)
	draw_string(Glass.MONO, Vector2(x + 8, at.y + 20), Glass.fit(Glass.MONO, real, 17, real_w - 14), Glass.LEFT, -1, 17, Glass.fade(Glass.DIM, a))

func _line_row(at: Vector2, inner: float, a: float, s: String, color: Color) -> void:
	Glass.text(self, Glass.RAJ, at + Vector2(0, 20), Glass.fit(Glass.RAJ, s, 21, inner), 21, Glass.fade(color, a))

func _rule_row(at: Vector2, inner: float, a: float) -> void:
	draw_line(at + Vector2(0, 7), at + Vector2(inner, 7), Glass.fade(Glass.FAINT, a), 1.0)

func _prompt_row(at: Vector2, inner: float, a: float, prompt: Dictionary) -> void:
	var amber := Palette.state_color("needs_input")
	Glass.stripes(self, Rect2(at.x, at.y + 3, inner, 7), Glass.fade(amber, 0.8 * a * Glass.beat(6.0, 0.4)), 16)
	var ask := "WANTS AN ANSWER" if prompt.get("can_answer", true) else "WAITS AT ITS OWN SCREEN"
	Glass.text(self, Glass.RAJ_BOLD, at + Vector2(0, 33), ask, 22, Glass.fade(amber, a))
	Glass.text(self, Glass.MONO, at + Vector2(0, 57), Glass.fit(Glass.MONO, str(prompt.get("summary", "")), 18, inner), 18, Glass.fade(Glass.PALE, a))

func _mono_row(at: Vector2, inner: float, a: float, s: String) -> void:
	Glass.text(self, Glass.MONO, at + Vector2(0, 19), Glass.fit(Glass.MONO, s, 18, inner), 18, Glass.fade(Glass.PALE, a))

func _message_row(at: Vector2, inner: float, a: float, s: String) -> void:
	Glass.text(self, Glass.RAJ, at + Vector2(0, 21), Glass.fit(Glass.RAJ, s, 24, inner), 24, Glass.fade(Glass.PALE, 0.92 * a))

## Why one should keep off is never cut short where a second line helps.
func _work(w: Dictionary) -> Dictionary:
	if w["kind"] != "held":
		return _row(5, 29, _work_row.bind(w, 1))
	var lines := Glass.rows(Glass.RAJ, w["text"], 21, width() - 44.0 - WORD_WIDE, 3 if tight() else 2).size()
	return _row(9, 5 + 24 * lines, _work_row.bind(w, lines))

## A task, a port, a branch, a finished command, or a hand that says stop. Each has its sign and its word.
func _work_row(at: Vector2, inner: float, a: float, w: Dictionary, lines: int) -> void:
	var held: bool = w["kind"] == "held"
	var c := Glass.fade(Palette.state_color("needs_input") if held else Glass.DIM, a)
	if held:
		Glass.plate(self, Rect2(at.x - 6, at.y + 1, inner + 10, 3 + 24 * lines), 6, Glass.fade(c, 0.14), c, 1.2)
	_sign(at + Vector2(8, 15), w["kind"], c)
	var word: String = {"held": "HELD", "task": "TASK", "port": "PORT", "branch": "BRANCH", "exit": "LAST"}[w["kind"]]
	Glass.text(self, Glass.RAJ_BOLD, at + Vector2(24, 21), word, 18, c)
	var mono: bool = w["kind"] in ["port", "branch", "exit"]
	var font: Font = Glass.MONO if mono else Glass.RAJ
	var fs := 16 if mono else 21
	var said := Glass.rows(font, w["text"], fs, inner - WORD_WIDE, lines)
	for i in said.size():
		Glass.text(self, font, at + Vector2(WORD_WIDE, 21 + 24 * i), said[i], fs, Glass.fade(Glass.PALE, a))

func _sign(at: Vector2, kind: String, c: Color) -> void:
	match kind:
		"held":
			draw_colored_polygon(PackedVector2Array(range(8).map(func(i: int) -> Vector2: return at + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * 9.5)), c)
			draw_rect(Rect2(at - Vector2(5.5, 1.6), Vector2(11, 3.2)), Palette.INK)
		"task":
			draw_rect(Rect2(at - Vector2(7, 7), Vector2(14, 14)), c, false, 1.8)
			draw_polyline(PackedVector2Array([at + Vector2(-3.5, 0), at + Vector2(-0.5, 3.5), at + Vector2(4, -3.5)]), c, 2.0, true)
		"port":
			draw_arc(at, 7.0, 0, TAU, 24, c, 1.8, true)
			for x: float in [-2.8, 2.8]:
				draw_line(at + Vector2(x, -2.5), at + Vector2(x, 2.5), c, 2.2, true)
		"branch":
			draw_line(at + Vector2(-4, -6), at + Vector2(-4, 7), c, 1.8, true)
			draw_polyline(PackedVector2Array([at + Vector2(-4, 4), at + Vector2(4, 0), at + Vector2(4, -4)]), c, 1.8, true)
			for p: Vector2 in [Vector2(-4, -6), Vector2(-4, 7), Vector2(4, -5)]:
				draw_circle(at + p, 2.8, c, true, -1.0, true)
		_:
			draw_polyline(PackedVector2Array([at + Vector2(-6, -5), at + Vector2(-1, 0), at + Vector2(-6, 5)]), c, 2.0, true)
			draw_line(at + Vector2(1, 5), at + Vector2(7, 5), c, 2.0, true)

func _gauge_row(at: Vector2, inner: float, a: float, percent: int) -> void:
	_gauge(at + Vector2(0, 26), inner, percent, a)

func _counts_row(at: Vector2, inner: float, a: float, agent: Dictionary) -> void:
	var cx := at.x
	var y := at.y + 26
	var subs: Array = agent.get("subagents", [])
	for cell: Array in [["QUEUE", int(agent.get("queued", 0))], ["UNREAD MAIL" if inner > 360.0 else "MAIL", int(agent.get("unread", 0))], ["DRONES", subs.size()]]:
		var live: bool = cell[1] > 0
		var n := str(cell[1])
		var color := Glass.fade(Glass.ORANGE if live else Glass.fade(Glass.DIM, 0.62), a)
		Glass.text(self, Glass.RAJ_BOLD, Vector2(cx, y), n, 27, color)
		var nw := Glass.measure(Glass.RAJ_BOLD, n, 27) + 7
		Glass.text(self, Glass.RAJ, Vector2(cx + nw, y - 1), cell[0], 20, Glass.fade(Glass.DIM, a if live else a * 0.62))
		cx += nw + Glass.measure(Glass.RAJ, cell[0], 20) + 26

## Who does the manager's thinking.
func _office_line(m: Dictionary) -> String:
	if m.get("mode", "") != "agent":
		return "Built in  ·  costs nothing, uses no AI"
	if Store.is_recorded():
		return "Recorded, like everybody here"
	return "%s  ·  uses your own account" % str(m.get("harness_label", m.get("harness", "an agent")))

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
	var full := percent / 100.0 * CELLS * (1.0 if Settings.calm else smoothstep(0.05, 0.55, _age))
	var cell := bar / CELLS
	for i in CELLS:
		var on := clampf(full - i, 0.0, 1.0)
		var r := Rect2(x + i * cell, at.y - 14, cell - 3.0, 14)
		draw_rect(r, Glass.fade(Glass.FAINT, a * 0.7))
		if on > 0.0:
			draw_rect(Rect2(r.position, Vector2(r.size.x * on, r.size.y)), Glass.fade(color, a))
	Glass.text(self, Glass.RAJ_BOLD, Vector2(at.x + width - lw, at.y + 1), label, 23, Glass.fade(color, a))

func _machine(w: Dictionary) -> Array[Dictionary]:
	var running: bool = w.get("kind", "") == "process"
	var line := "MACHINE  ·  " + str(_running(w).get("name", "")) + " runs here" if running else "NOBODY AT THIS DESK  ·  shell at its prompt"
	var out: Array[Dictionary] = [
		_row(10, 38, func(at: Vector2, inner: float, a: float) -> void: Glass.text(self, Glass.RAJ_BOLD, at + Vector2(0, 28), Glass.fit(Glass.RAJ_BOLD, str(w.get("title", "")).to_upper(), 34, inner), 34, Glass.fade(Glass.ORANGE, a))),
		_row(9, 27, _line_row.bind(line, Glass.PALE)),
		_row(4, 26, func(at: Vector2, inner: float, a: float) -> void: Glass.text(self, Glass.MONO, at + Vector2(0, 19), Glass.fit(Glass.MONO, str(w.get("cwd", "")), 17, inner), 17, Glass.fade(Glass.DIM, a)))]
	for work in Words.work_of(w.get("id", "")):
		out.append(_work(work))
	return out

func _thing(a: float) -> void:
	var s := str(_target["title"]).to_upper()
	Glass.text(self, Glass.RAJ_BOLD, Vector2(size.x / 2.0 - 300, size.y / 2.0 + 62), Glass.fit(Glass.RAJ_BOLD, s, 26, 600), 26, Glass.fade(Glass.ORANGE, a), Glass.CENTER, 600)

## The program in a window. TUIOS may say null.
static func _running(w: Dictionary) -> Dictionary:
	var p: Variant = w.get("process")
	return p if p is Dictionary else {}
