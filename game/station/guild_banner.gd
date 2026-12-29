class_name GuildBanner
extends Node3D
## Sessions that try the same thing (a fan: session.group) form a guild. Each of their rooms hangs the same banner, made up from the
## name of the group, and a slate that keeps the tally of all attempts: branch, state, one stroke for each task that is done.
## The one who is ahead has a star, the one whose room this is an arrow.
## Place it on a wall: origin where the rod meets it, front to +Z. The cloth is 0.9 m wide and 1.95 m long, the slate 1 m wide.
## SIZE is what both take with the slate at a side: from 0.66 m on the other side of the rod's middle to 1.60 m on the slate's.
## It is not there for a session without a group. setup(session); it follows the Bus from then on.

const SIZE := Vector2(2.26, 2.00)
const HAND: Font = preload("res://station/fonts/Kalam-Bold.ttf")
const ROWS := 6
const ROW := 0.0800                 ## metres between two lines on the slate
const STROKES := 30                 ## for each line at most
const CLOTH := Vector2(0.88, 1.90)
const CHALK := Color("#A9A596")

## Where the slate hangs: 1 to the right of the banner, -1 to the left, 0 below it.
@export_enum("left:-1", "below:0", "right:1") var slate_side := 1:
	set(v):
		slate_side = v
		_place_slate()

var session_id := ""
var group := ""
var attempts: Array[Dictionary] = []        ## as they stand on the slate, best first

var _cloth := MeshInstance3D.new()
var _dye := ShaderMaterial.new()
var _slate := Node3D.new()
var _title: Label3D
var _star: Label3D                    ## beside the one who is ahead
var _arrow: Label3D                   ## beside the one of this room
var _names: Label3D
var _states: Label3D
var _tally := MultiMesh.new()
var _drop: Tween
static var _shape: ArrayMesh

func _init() -> void:
	visible = false
	add_child(StationKit.make("banner_rod"))
	_dye.shader = preload("res://station/guild_cloth.gdshader")
	_cloth.mesh = _sheet()
	_cloth.material_override = _dye
	_cloth.position = Vector3(0, 0, 0.105)
	_cloth.custom_aabb = AABB(Vector3(-0.6, -2.1, -0.15), Vector3(1.2, 2.3, 0.4))
	add_child(_cloth)
	_slate.add_child(StationKit.make("slate"))
	add_child(_slate)
	_place_slate()
	_title = _chalk(HORIZONTAL_ALIGNMENT_CENTER, Vector3(0, -0.083, 0.0172), 0.00072)
	_star = _chalk(HORIZONTAL_ALIGNMENT_CENTER, Vector3(-0.420, 0, 0.0172), 0.00054)
	_star.text = "\u2605"
	_arrow = _chalk(HORIZONTAL_ALIGNMENT_CENTER, Vector3(-0.420, 0, 0.0172), 0.00044)
	_arrow.text = "\u25b6"
	for l: Label3D in [_star, _arrow]:
		l.font = StationKit.SIGN
		l.modulate = Color("#E0A030")
	_names = _chalk(HORIZONTAL_ALIGNMENT_LEFT, Vector3(-0.385, -0.150, 0.0172), 0.00052)
	_states = _chalk(HORIZONTAL_ALIGNMENT_RIGHT, Vector3(0.445, -0.150, 0.0172), 0.00052)
	for l: Label3D in [_names, _states]:
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_tally.transform_format = MultiMesh.TRANSFORM_3D
	var bar := BoxMesh.new()
	bar.size = Vector3(0.0042, 0.040, 0.0006)
	_tally.mesh = bar
	_tally.instance_count = ROWS * STROKES
	_tally.visible_instance_count = 0
	var strokes := MultiMeshInstance3D.new()
	strokes.multimesh = _tally
	strokes.material_override = StationKit.paper("", 1.0, 0.30)
	strokes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slate.add_child(strokes)
	StationKit.detail(self, 40.0)

func _ready() -> void:
	Bus.session_changed.connect(_on_session)
	Bus.session_added.connect(_on_session)
	Bus.session_removed.connect(func(_id: String) -> void: _refresh())
	Bus.agent_changed.connect(func(id: String, _a: Dictionary, _p: String) -> void:
		if group != "" and Store.session(str(Store.window(id).get("session", ""))).get("group", "") == group: _refresh())

func setup(session: Dictionary) -> void:
	session_id = str(session.get("id", ""))
	apply(session)

func apply(session: Dictionary) -> void:
	var its: Variant = session.get("group")
	var now: String = its if its is String else ""
	if now != group:
		group = now
		_hang(group != "")
	if group != "":
		_write()

## The guild's own colour, also for doors and badges.
static func colour_of(the_group: String) -> Color:
	return _heraldry(the_group)[0]

## Who tries what in this group, best first: {id, name, done, total, state, own}.
static func standings(the_group: String, own_id := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in Store.sessions.values():
		if the_group == "" or not s.get("group") is String or s["group"] != the_group:
			continue
		var done := 0
		var total := 0
		for t: Variant in s["tasks"] if s.get("tasks") is Array else []:
			if t is Dictionary and t.get("state") != "dropped":
				total += 1
				done += int(t.get("state") == "done")
		var branch := str(s.get("branch", "")) if s.get("branch") is String and s["branch"] != "" else str(s.get("name", ""))
		out.append({"id": str(s.get("id", "")), "name": branch, "done": done, "total": total, "state": _state_of(s), "own": s.get("id") == own_id})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["done"] != b["done"]:
			return a["done"] > b["done"]
		return a["name"].naturalnocasecmp_to(b["name"]) < 0)
	return out

## The names without what they all begin with, which the name of the group says already: "fan/retry-1" and "fan/retry-2" are 1 and 2.
static func what_differs(list: Array[Dictionary]) -> PackedStringArray:
	var names := PackedStringArray()
	for a in list:
		names.append(a["name"])
	if names.size() < 2:
		return names
	var same := 0
	while names[0].length() > same and Array(names).all(func(n: String) -> bool: return n.length() > same and n[same] == names[0][same]):
		same += 1
	# Back to the beginning of a word, and one word more where next to nothing would be left.
	var least: int = Array(names).map(func(n: String) -> int: return n.length()).min()
	while same > 0 and (not names[0][same - 1] in "/-_. " or least - same < 3):
		same -= 1
	for i in names.size():
		names[i] = names[i].substr(same)
	return names

## What most needs to be said about the agents of a session.
static func _state_of(s: Dictionary) -> String:
	var found := {}
	for w: Variant in s["windows"] if s.get("windows") is Array else []:
		if w is Dictionary and w.get("agent") is Dictionary:
			found[str(w["agent"].get("state", "unknown"))] = true
	for state: String in ["needs_input", "errored", "limit_reached", "working", "done", "idle", "unknown"]:
		if found.has(state):
			return state
	return ""

func _on_session(s: Dictionary) -> void:
	if s.get("id") == session_id:
		apply(s)
	else:
		_refresh()

func _refresh() -> void:
	if group != "":
		_write()

func _hang(up: bool) -> void:
	if _drop:
		_drop.kill()
	visible = up
	if not up:
		attempts = []
		return
	var h := _heraldry(group)
	_dye.set_shader_parameter("field", h[0])
	_dye.set_shader_parameter("second", h[1])
	_dye.set_shader_parameter("division", h[2])
	_dye.set_shader_parameter("emblem", h[3])
	_dye.set_shader_parameter("unrolled", 1.0)
	if is_inside_tree():
		Sfx.play_at("chain", self, -8.0)
		_drop = create_tween()
		_drop.tween_method(func(t: float) -> void: _dye.set_shader_parameter("unrolled", t), 0.04, 1.0, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Field, second colour, division of the field, emblem.
static func _heraldry(the_group: String) -> Array:
	var h := Palette.hash_of("guild " + the_group)
	var fields: Array[Color] = [Color("#7A1414"), Color("#123A6B"), Color("#14522E"), Color("#5A2172"), Color("#8A4A08"), Color("#0E5558"), Color("#7A1648"), Color("#2E3238")]
	var seconds: Array[Color] = [Color("#D9A441"), Color("#D8D2C0"), Color("#0F0F12")]
	return [fields[h % 8], seconds[h / 8 % 3], h / 32 % 5, h / 256 % 6]

func _write() -> void:
	var before := {}
	for a in attempts:
		before[a["id"]] = a["done"]
	attempts = standings(group, session_id)
	_title.text = StationKit.clean(group, 60).to_upper()
	StationKit.fit(_title, 0.84, 0.095)
	_title.pixel_size = minf(_title.pixel_size, 0.00072)
	var shown: Array[Dictionary] = []
	shown.assign(attempts.slice(0, ROWS))
	# One's own line is always there.
	for i in range(ROWS, attempts.size()):
		if attempts[i]["own"]:
			shown[ROWS - 1] = attempts[i]
	var names := PackedStringArray()
	var states := PackedStringArray()
	var strokes := 0
	var short := what_differs(shown)
	for i in shown.size():
		var a := shown[i]
		var y := -0.150 - ROW * (i + 0.42)
		if i == 0:
			_star.position.y = y
		if a["own"]:
			_arrow.position.y = y
		names.append(NamePlate.shorten(short[i], HAND, 96, 0.455 / _names.pixel_size))
		states.append("%d/%d" % [a["done"], a["total"]] if a["total"] > 0 else Palette.state_label(a["state"]).to_lower() if a["state"] != "" else "empty")
		strokes = _strike(strokes, mini(a["done"], STROKES), 0.090, -0.150 - ROW * (i + 0.5))
	# Whoever leads has the star, also in the room of the leader.
	_star.visible = not attempts.is_empty() and attempts[0]["done"] > 0
	_arrow.visible = not (_star.visible and shown[0]["own"])
	_names.text = "\n".join(names)
	_states.text = "\n".join(states)
	_tally.visible_instance_count = strokes
	for a in attempts:
		if is_inside_tree() and before.has(a["id"]) and a["done"] > before[a["id"]]:
			Sfx.play_at("paper", _slate, -12.0)
			break

## Strokes in fives, the fifth across the others. Returns the next free instance.
func _strike(first: int, count: int, x: float, y: float) -> int:
	var pitch := minf(0.0145, 0.250 / maxf(count + count / 5, 1.0))
	for i in count:
		var at := x + (i + i / 5) * pitch
		var turn := Basis(Vector3.BACK, ((i * 37 + first) % 9 - 4) * 0.022)
		if i % 5 == 4:
			at -= pitch * 2.5
			turn = Basis(Vector3.BACK, -1.05).scaled_local(Vector3(1, 1.35, 1))
		_tally.set_instance_transform(first + i, Transform3D(turn, Vector3(at, y, 0.0168 + 0.0004 * (i % 5))))
	return first + count

func _chalk(align: HorizontalAlignment, at: Vector3, pixel: float) -> Label3D:
	var l := StationKit.label(HAND, 96, CHALK, 0.05)
	l.pixel_size = pixel
	l.shaded = false                # chalk catches what light there is
	l.horizontal_alignment = align
	l.position = at
	# The font's own line is higher than the lines on the slate.
	l.line_spacing = ROW / pixel - HAND.get_height(96)
	_slate.add_child(l)
	return l

func _place_slate() -> void:
	_slate.position = Vector3(1.10 * slate_side, -0.28 if slate_side != 0 else -2.12, 0.0)

static func _sheet() -> ArrayMesh:
	if _shape:
		return _shape
	const N := Vector2i(16, 28)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in N.y + 1:
		for x in N.x + 1:
			var u := Vector2(x / float(N.x), y / float(N.y))
			st.set_uv(u)
			st.set_normal(Vector3.BACK)
			st.set_tangent(Plane(1, 0, 0, 1))
			# Two tails: the middle ends higher than the sides.
			var long := CLOTH.y - 0.26 * (1.0 - absf(u.x * 2.0 - 1.0))
			st.add_vertex(Vector3((u.x - 0.5) * CLOTH.x, -u.y * long, 0.0))
	for y in N.y:
		for x in N.x:
			var a := y * (N.x + 1) + x
			for j: int in [a, a + 1, a + N.x + 1, a + 1, a + N.x + 2, a + N.x + 1]:
				st.add_index(j)
	_shape = st.commit()
	return _shape
