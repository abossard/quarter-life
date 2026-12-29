class_name DirectoryBoard
extends Node3D
## The keep's index on a wall: every floor, every room, how its people are. Reads the level's directory. Faces +Z.

const SIZE := Vector2(2.5, 2.1)
const ROWS := 19

var here := 0
var _rows := Node3D.new()

func _init(storey := 0) -> void:
	here = storey
	name = "Directory"

func _ready() -> void:
	var k := MeshKit.new()
	var wood := LevelMats.wood()
	var brass := LevelMats.brass()
	k.box(wood, Vector3(0, 0, 0.04), Vector3(SIZE.x + 0.24, SIZE.y + 0.24, 0.08), 0.02)
	for s: float in [-1.0, 1.0]:
		k.box(wood, Vector3(s * (SIZE.x * 0.5 + 0.08), 0, 0.09), Vector3(0.14, SIZE.y + 0.3, 0.12), 0.03)
		k.box(wood, Vector3(0, s * (SIZE.y * 0.5 + 0.08), 0.09), Vector3(SIZE.x + 0.3, 0.14, 0.12), 0.03)
	k.box(LevelMats.rubber(), Vector3(0, 0, 0.086), Vector3(SIZE.x, SIZE.y, 0.01), 0.0)
	k.box(brass, Vector3(0, SIZE.y * 0.5 + 0.27, 0.07), Vector3(1.7, 0.26, 0.06), 0.02)
	# A picture lamp over it.
	k.tube(brass, PackedVector3Array([Vector3(0, SIZE.y * 0.5 + 0.4, 0.05), Vector3(0, SIZE.y * 0.5 + 0.55, 0.2), Vector3(0, SIZE.y * 0.5 + 0.5, 0.42)]), 0.014, 6, 0.1)
	k.box(brass, Vector3(0, SIZE.y * 0.5 + 0.47, 0.42), Vector3(1.0, 0.06, 0.1), 0.02)
	k.box(Mats.glow(Color("#FFD9A0"), 3.0), Vector3(0, SIZE.y * 0.5 + 0.435, 0.42), Vector3(0.92, 0.012, 0.06), 0.0)
	add_child(k.instance("Cabinet"))
	var head := KeepSigns.letters("DIRECTORY", "stone", 0.17, LevelMats.gilt(), 0.012)
	head.position = Vector3(0, SIZE.y * 0.5 + 0.27, 0.105)
	add_child(head)
	add_child(_rows)
	var touch := StaticBody3D.new()
	touch.collision_layer = 1 | 8
	touch.collision_mask = 0
	KeepParts.collide_box(touch, Vector3(0, 0, 0.08), Vector3(SIZE.x + 0.3, SIZE.y + 0.3, 0.2))
	add_child(touch)

func interact_info() -> Dictionary:
	return {"kind": "prop", "title": "Directory", "label": "READ", "reach": 3.2}

## Opens the same map as the directory key.
func interact(_player: Node) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = "directory"
		e.pressed = down
		Input.parse_input_event(e)

func refresh(directory: Array) -> void:
	for c in _rows.get_children():
		c.queue_free()
	var lines: Array = []
	for i in directory.size():
		var ids: Array = directory[i]["sessions"]
		lines.append({"floor": i, "text": str(directory[i]["title"]), "count": ids.size()})
		for id: String in ids:
			var s := Store.session(id)
			lines.append({"session": s, "floor": i})
	var columns := clampi(ceili(float(lines.size()) / ROWS), 1, 3)
	var per := maxi(ceili(float(lines.size()) / columns), 12)
	var line_height := (SIZE.y - 0.16) / per
	var width := (SIZE.x - 0.16) / columns
	var bars := MeshKit.new()
	for n in mini(lines.size(), per * columns):
		var line: Dictionary = lines[n]
		var x := -SIZE.x * 0.5 + 0.08 + int(float(n) / per) * width
		var y := SIZE.y * 0.5 - 0.08 - (n % per + 0.5) * line_height
		var h := line_height * 0.86
		if line.has("session"):
			var s: Dictionary = line["session"]
			var accent := Palette.accent_of(s)
			bars.box(Mats.glow(accent, 1.8), Vector3(x + 0.13, y, 0.096), Vector3(0.05, h * 0.55, 0.008), 0.0)
			_text(KeepSigns.clean(str(s.get("label", s.get("name", "")))).to_upper(), "crt", h, accent.lerp(Color.WHITE, 0.35) * 1.15, x + 0.2, y, width - 0.75)
			var chips := x + width - 0.08
			for state: String in ["errored", "needs_input", "working"]:
				var c := 0
				for w: Dictionary in s.get("windows", []):
					if w.get("agent") is Dictionary and w["agent"].get("state", "") == state:
						c += 1
				if c > 0:
					var l := _text(str(c), "crt", h, Palette.state_color(state) * 1.5, chips - 0.08, y, 0.2)
					bars.box(Mats.glow(Palette.state_color(state), 2.0), Vector3(chips - 0.13, y, 0.096), Vector3(0.028, 0.028, 0.008), 0.0)
					l.position.x = chips - 0.09
					chips -= 0.17
		else:
			var mine: bool = line["floor"] == here
			bars.box(Mats.plain(Color("#3A2208") if mine else Color("#191B1F"), 0.6), Vector3(x + width * 0.5 - 0.02, y, 0.093), Vector3(width - 0.04, line_height * 0.94, 0.004), 0.0)
			_text("%d  %s" % [line["floor"], str(line["text"]).to_upper()], "sign", h * 0.92, (Palette.ORANGE if mine else Palette.BONE) * 1.2, x + 0.03, y, width * 0.68)
			if mine:
				var l := _text("YOU ARE HERE", "sign", h * 0.62, Palette.ORANGE * 1.2, 0, y, width * 0.3)
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				l.position.x = x + width - 0.08
	_rows.add_child(bars.instance("Bars"))

func _text(text: String, font_id: String, height: float, color: Color, x: float, y: float, limit: float) -> Label3D:
	var l := KeepSigns.label(text, font_id, height, Color(color, 1.0), false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.position = Vector3(x, y, 0.1)
	var w := l.get_aabb().size.x
	if w > limit:
		l.scale.x = limit / w
	_rows.add_child(l)
	return l
