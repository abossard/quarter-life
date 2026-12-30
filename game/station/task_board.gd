class_name TaskBoard
extends Node3D
## A cork board with one card for every task of a session, in four columns: todo, doing, review, done. A card that moves on is taken
## off, carried over and pinned again; one that is dropped falls to the floor. To be read from three metres.
## Place it on a wall: origin in the middle of the board, front to +Z, 2.72 m wide and 1.72 m high, the lamp reaches 0.28 m out and
## 0.2 m over the frame. Then setup(session); it follows Bus.session_changed by itself, or call apply(session).

const SIZE := Vector2(2.72, 1.72)
const COLUMNS: Array[String] = ["todo", "doing", "review", "done"]
const TITLES := {"todo": "TODO", "doing": "DOING", "review": "REVIEW", "done": "DONE"}
const HAND: Font = preload("res://station/fonts/Kalam-Bold.ttf")
const WIDE := 0.65                  ## of a column
const CARD := Vector2(0.575, 0.205)
const TOP_ROW := 0.480              ## y of the middle of the first card
const LAST_ROW := -0.672            ## of the last one that has room
const PITCH := 0.222
const MOST := 32                    ## the protocol sends 24 at most
const TEXT_WIDE := 0.525
const JOKES: Array[String] = ["NOTHING TO DO.\nSuspicious.", "All quiet.\nWho hid the tasks?", "This space for rent.\nApply within.", "No tasks.\nWater the plants?"]

var session_id := ""

var _cards := {}                    ## id -> Card
var _fallen: Array[Card] = []
var _paper := MultiMesh.new()
var _pins := MultiMesh.new()
var _heads: Array[Label3D] = []
var _note := Node3D.new()
var _note_text: Label3D
var _lamp := OmniLight3D.new()
var _settled := false
var _quiet_until := 0.0

## A task as it hangs, flies or falls.
class Card:
	var id := ""
	var state := ""
	var title := ""
	var who := ""
	var colour := Color.WHITE
	var root := Node3D.new()        ## carries the writing; the paper and the pin are drawn with all the others
	var words: Label3D
	var hand: Label3D
	var goal := Vector3.ZERO
	var lean := 0.0
	var start := Vector3.ZERO
	var start_lean := 0.0
	var t := 1.0                    ## of the way from start to goal
	var takes := 0.6
	var falls := false

func _init() -> void:
	add_child(StationKit.make("board_frame"))
	var back := MeshInstance3D.new()
	back.mesh = _backing()
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back)
	for i in COLUMNS.size():
		var l := StationKit.label(StationKit.SIGN, 96, Color("#FFDDA8"), 0.102)
		l.position = Vector3(_column_x(i) - 0.135, 0.7085, 0.0125)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(l)
		_heads.append(l)
	var pin := StationKit.make("card_pin").get_child(0) as MeshInstance3D
	var sheet := QuadMesh.new()
	sheet.size = CARD
	sheet.center_offset.z = 0.0012
	for pair: Array in [[_paper, sheet, "card"], [_pins, pin.mesh, "pin"]]:
		var mm: MultiMesh = pair[0]
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true        # OpenGL multiplies the colours of the mesh with them, and without any they are black
		mm.mesh = pair[1]
		mm.instance_count = MOST * 2
		for i in MOST * 2:
			mm.set_instance_color(i, Color.WHITE)
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var mat := ShaderMaterial.new()
		mat.shader = load("res://station/%s.gdshader" % pair[2])
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1.5, -2.6, -0.1), Vector3(3.0, 3.6, 1.0))
		add_child(mi)
	pin.get_parent().free()
	_make_note()
	_lamp.position = Vector3(0, 0.42, 1.05)
	_lamp.light_color = Color("#FFD9A6")
	_lamp.light_energy = 1.35
	_lamp.light_specular = 0.15
	_lamp.omni_range = 2.7
	_lamp.omni_attenuation = 0.7
	_lamp.distance_fade_enabled = true
	_lamp.distance_fade_begin = 15.0
	_lamp.distance_fade_length = 4.0
	add_child(_lamp)
	set_process(false)

func _ready() -> void:
	Bus.session_changed.connect(func(s: Dictionary) -> void: if s.get("id") == session_id: apply(s))
	Bus.agent_changed.connect(_on_agent)

func setup(session: Dictionary) -> void:
	session_id = str(session.get("id", ""))
	_settled = false
	_note_text.text = JOKES[Palette.hash_of(session_id) % JOKES.size()]
	StationKit.fit(_note_text, 0.50, 0.25)
	apply(session)
	_settled = true

## Pins, moves and takes off cards until the board says what the session says.
func apply(session: Dictionary) -> void:
	var seen := {}
	var places := [0, 0, 0, 0]
	var sizes := [0, 0, 0, 0]
	var tasks := read(session)
	for t in tasks:
		sizes[COLUMNS.find(t["state"])] += 1
	for t in tasks:
		var id: String = t["id"]
		seen[id] = true
		var card: Card = _cards.get(id)
		if card == null:
			card = _pin_new(id)
		_write(card, t)
		var column := COLUMNS.find(t["state"])
		_send(card, column, places[column], sizes[column])
		card.state = t["state"]
		places[column] += 1
	for id: String in _cards.keys():
		if not seen.has(id):
			_let_fall(_cards[id])
			_cards.erase(id)
	for i in COLUMNS.size():
		_heads[i].text = "%s %d" % [TITLES[COLUMNS[i]], sizes[i]]
		_heads[i].modulate = Color("#FFDDA8") if sizes[i] > 0 else Color("#8C7650")
	_note.visible = tasks.is_empty()
	_draw_cards()
	set_process(true)

## How many cards hang in a column.
func count(state: String) -> int:
	var n := 0
	for c: Card in _cards.values():
		n += int(c.state == state)
	return n

## True while cards are on their way.
func is_moving() -> bool:
	return is_processing()

## What the board can show of session.tasks: {id, title, state, who, colour} each. Dropped ones and nonsense are left out.
static func read(session: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids := {}
	var all: Variant = session.get("tasks")
	for t: Variant in all if all is Array else []:
		if not t is Dictionary or out.size() >= MOST:
			continue
		var title := StationKit.clean(str(t.get("title", "")) if t.get("title") is String else "", 90)
		var id := str(t.get("id", ""))
		var state := str(t.get("state", "todo"))
		if state == "dropped" or (title == "" and id == ""):
			continue
		id = id if id != "" else title
		if ids.has(id):
			continue
		ids[id] = true
		var window := str(t.get("window", ""))
		var by := str(t.get("by", ""))
		var who := ""
		if Store.windows.has(window):
			who = Store.name_of(window)
		elif by != "":
			who = "from " + DeskThings.who(by)
		out.append({"id": id, "title": title if title != "" else id, "state": state if state in COLUMNS else "todo", "who": StationKit.clean(who, 28),
			"colour": TeamPennant.colour_of(window) if Store.windows.has(window) else Color("#8A8272")})
	return out

# --- one card ---

func _pin_new(id: String) -> Card:
	var card := Card.new()
	card.id = id
	var h := Palette.hash_of("card " + id)
	card.lean = deg_to_rad((h % 100) * 0.032 - 1.6)
	card.words = StationKit.label(HAND, 96, Color("#1B2338"), 0.080)
	card.words.position = Vector3(-TEXT_WIDE * 0.5, 0.0, 0.0030)
	card.words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	card.words.line_spacing = -46.0
	card.hand = StationKit.label(StationKit.SIGN, 64, Color("#7A3B14"), 0.036)
	card.hand.position = Vector3(TEXT_WIDE * 0.5, -CARD.y * 0.5 + 0.022, 0.0030)
	card.hand.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	card.hand.visibility_range_end = 9.0
	card.root.add_child(card.words)
	card.root.add_child(card.hand)
	add_child(card.root)
	card.root.position = Vector3(0.0, -0.3, 0.75)
	card.goal = card.root.position
	_cards[id] = card
	return card

func _write(card: Card, t: Dictionary) -> void:
	card.colour = t["colour"]
	if card.who != t["who"]:
		card.who = t["who"]
		card.hand.text = card.who
		StationKit.fit(card.hand, TEXT_WIDE * 0.9, 0.036)
	if card.title == t["title"]:
		return
	card.title = t["title"]
	# Large for few words, smaller for many; never more than two lines.
	for size: float in [0.00068, 0.00060, 0.00053]:
		var lines := two_lines(card.title, TEXT_WIDE / size)
		card.words.text = lines
		card.words.pixel_size = size
		if not lines.ends_with("\u2026"):
			break
	card.words.position.y = CARD.y * 0.5 - (0.010 if card.words.text.contains("\n") else 0.030)

## Breaks between words into two lines of at most `wide` font pixels; what is left over is cut.
static func two_lines(text: String, wide: float) -> String:
	var fits := func(s: String) -> bool: return HAND.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x <= wide
	if fits.call(text):
		return text
	var first := ""
	var words := text.split(" ", false)
	while not words.is_empty() and fits.call((first + " " + words[0]).strip_edges()):
		first = (first + " " + words[0]).strip_edges()
		words.remove_at(0)
	if first == "":
		# One word that is too long by itself.
		first = NamePlate.shorten(text, HAND, 96, wide)
		return first if first.ends_with("\u2026") else first
	var second := " ".join(words)
	if not fits.call(second):
		var low := 0
		var high := second.length() - 1
		while low < high:
			var keep := (low + high + 1) / 2
			if fits.call(second.left(keep).strip_edges() + "\u2026"):
				low = keep
			else:
				high = keep - 1
		second = second.left(low).strip_edges() + "\u2026"
	return first + "\n" + second

func _send(card: Card, column: int, row: int, rows: int) -> void:
	var pitch := minf(PITCH, (TOP_ROW - LAST_ROW) / maxf(rows - 1, 1))
	var jitter := (Palette.hash_of(card.id) % 7 - 3) * 0.003
	# A column that is too full shows the head of every card: each lies a little over the one before.
	var goal := Vector3(_column_x(column) + jitter, TOP_ROW - row * pitch, 0.013 + (row * 0.0022 if pitch < CARD.y + 0.004 else 0.0))
	if goal.is_equal_approx(card.goal):
		return
	var here := card.root.position
	card.goal = goal
	card.start = here
	card.start_lean = card.root.rotation.z
	if not _settled or not is_inside_tree():
		card.t = 1.0
		card.root.position = goal
		card.root.rotation.z = card.lean
		return
	card.t = 0.0
	card.takes = 0.45 + here.distance_to(goal) * 0.42
	_play("paper", card, -10.0)

func _let_fall(card: Card) -> void:
	if not _settled or not is_inside_tree():
		card.root.queue_free()
		return
	card.falls = true
	card.t = 0.0
	card.takes = 1.1
	card.start = card.root.position
	card.start_lean = card.root.rotation.z
	_fallen.append(card)
	_play("prop_remove", card, -14.0)

func _process(delta: float) -> void:
	var busy := false
	for card: Card in _cards.values():
		if card.t >= 1.0:
			continue
		card.t = minf(card.t + delta / card.takes, 1.0)
		var t := smoothstep(0.0, 1.0, card.t)
		card.root.position = card.start.lerp(card.goal, t) + Vector3(0, 0.05, 0.16) * sin(PI * t)
		card.root.rotation.z = lerpf(card.start_lean, card.lean, t) + sin(PI * t) * 0.16 * signf(card.start.x - card.goal.x + 0.001)
		if card.t >= 1.0:
			card.root.position = card.goal
			card.root.rotation.z = card.lean
			_play("prop_place", card, -9.0)
		busy = true
	for card: Card in _fallen.duplicate():
		card.t += delta / card.takes
		card.root.position = card.start + Vector3(sin(card.t * 7.0) * 0.12, -1.7 * card.t * card.t, 0.10 + 0.25 * card.t)
		card.root.rotation = Vector3(-0.9 * card.t, sin(card.t * 6.0) * 0.5, card.start_lean + card.t * 1.4)
		if card.t >= 1.0:
			card.root.queue_free()
			_fallen.erase(card)
		busy = true
	_draw_cards()
	set_process(busy)

## Many cards at once sound like one hand, not like a hundred.
func _play(id: String, card: Card, db: float) -> void:
	var now := Store.played
	if now >= _quiet_until:
		_quiet_until = now + 0.09
		Sfx.play_at(id, card.root, db)

func _draw_cards() -> void:
	var n := 0
	var pins := 0
	for card: Card in _cards.values() + _fallen:
		if n >= _paper.instance_count:
			break
		var at := card.root.transform
		_paper.set_instance_transform(n, at)
		var dye := card.colour.srgb_to_linear()
		_paper.set_instance_custom_data(n, Color(dye.r, dye.g, dye.b, (Palette.hash_of(card.id) % 100) / 100.0))
		n += 1
		# In the hand there is no pin in it.
		if card.t >= 0.92 and not card.falls:
			_pins.set_instance_transform(pins, at * Transform3D(Basis.from_euler(Vector3(-0.25, 0.2, 0)).scaled(Vector3.ONE * 1.15), Vector3(0, CARD.y * 0.5 - 0.013, 0.001)))
			_pins.set_instance_custom_data(pins, dye)
			pins += 1
	_paper.visible_instance_count = n
	_pins.visible_instance_count = pins

func _on_agent(window_id: String, _agent: Dictionary, _previous: String) -> void:
	# A new name for somebody whose card hangs here.
	var s := Store.session(session_id)
	for t: Variant in s.get("tasks", []) if s.get("tasks") is Array else []:
		if t is Dictionary and t.get("window") == window_id:
			apply(s)
			return

# --- the board ---

static func _column_x(i: int) -> float:
	return (i - 1.5) * WIDE

## Cork, and over it the painted strip with the heads of the columns.
static func _backing() -> ArrayMesh:
	var out := ArrayMesh.new()
	var cork := StandardMaterial3D.new()
	cork.albedo_texture = load("res://station/textures/cork.png")
	cork.roughness = 1.0
	cork.uv1_scale = Vector3(2.60 / 0.36, 1.42 / 0.36, 1)
	cork.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var head := ShaderMaterial.new()
	head.shader = preload("res://station/board_head.gdshader")
	for part: Array in [[Vector2(2.60, 1.42), Vector3(0, -0.0925, 0.007), cork], [Vector2(2.60, 0.19), Vector3(0, 0.7085, 0.011), head]]:
		var q := QuadMesh.new()
		q.size = part[0]
		q.center_offset = part[1]
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q.get_mesh_arrays())
		out.surface_set_material(out.get_surface_count() - 1, part[2])
	return out

func _make_note() -> void:
	var sheet := MeshInstance3D.new()
	sheet.mesh = StationKit.slab(Vector2(0.58, 0.40), 0.0015, StationKit.paper("", 0.95, 0.10))
	sheet.rotation.x = PI / 2
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_note.add_child(sheet)
	_note_text = StationKit.label(HAND, 72, Color("#7A2A16"), 0.066)
	_note_text.line_spacing = -20.0
	_note_text.position.z = 0.0025
	_note.add_child(_note_text)
	var pin := StationKit.make("card_pin")
	pin.position = Vector3(0, 0.178, 0.0015)
	_note.add_child(pin)
	_note.position = Vector3(0.325, 0.12, 0.020)
	_note.rotation.z = 0.05
	_note.visible = false
	add_child(_note)
