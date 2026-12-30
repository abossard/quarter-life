class_name KeyCabinet
extends Node3D
## A key for every room, with a tag in the colour of its session and its name on it.
##
## Origin: the middle of the cabinet, at the wall. +Z into the room.

const Shell := preload("res://level/office_shell.gd")
const WIDE := 1.06
const HIGH := 1.18
const COLS := 5
const FEW := 10                 ## so many keys are large, and hang in every second row

var _keys := {}                ## session -> Node3D
var _said := []

func build() -> void:
	name = "KeyCabinet"
	var k := MeshKit.new()
	var wood := Shell.oak()
	var brass := StationKit.surface("brass")
	var w := WIDE * 0.5
	var h := HIGH * 0.5
	k.block(LevelMats.cloth(Color(0.30, 0.05, 0.06)), Vector3(-w, -h, 0), Vector3(w, h, 0.012), 0.0)
	for s: float in [-1.0, 1.0]:
		k.block(wood, Vector3(s * w - 0.022, -h, 0), Vector3(s * w + 0.022, h, 0.17), 0.006)
		k.block(wood, Vector3(-w - 0.022, s * h - 0.022, 0), Vector3(w + 0.022, s * h + 0.022, 0.17), 0.006)
	k.block(wood, Vector3(-w - 0.06, h + 0.022, 0), Vector3(w + 0.06, h + 0.055, 0.20), 0.012)
	for i in 4:
		var y := h - 0.09 - i * 0.27
		k.block(wood, Vector3(-w, y - 0.02, 0.01), Vector3(w, y + 0.02, 0.028), 0.004)
		for j in COLS:
			k.tube(brass, PackedVector3Array([_hook(j, y) + Vector3(0, 0, -0.03), _hook(j, y), _hook(j, y) + Vector3(0, 0.018, 0.008)]), 0.0035, 6, 0.006)
	add_child(k.instance("Cabinet"))
	# The door stands open to the right.
	var d := MeshKit.new()
	for x: float in [0.03, WIDE + 0.01]:
		d.block(wood, Vector3(x - 0.03, -h, -0.012), Vector3(x + 0.03, h, 0.012), 0.005)
	for y: float in [-h + 0.03, h - 0.03]:
		d.block(wood, Vector3(0.05, y - 0.03, -0.012), Vector3(WIDE, y + 0.03, 0.012), 0.005)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.75, 0.86, 0.80, 0.10)
	glass.roughness = 0.06
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	d.quad(glass, Vector3(0.05, -h + 0.05, 0), Vector3(WIDE, -h + 0.05, 0), Vector3(WIDE, h - 0.05, 0), Vector3(0.05, h - 0.05, 0))
	d.cylinder(brass, Vector3(WIDE + 0.01, -0.03, 0.012), 0.012, 0.05, 10, 0.003)
	var door := d.instance("Door")
	door.transform = Transform3D(Basis(Vector3.UP, -0.62), Vector3(w + 0.03, 0, 0.18))
	add_child(door)
	var head := KeepSigns.letters("KEYS", "brass", 0.075, LevelMats.gilt(), 0.008)
	head.position = Vector3(0, h + 0.105, 0.05)
	add_child(head)
	refresh()

static func _hook(j: int, y: float) -> Vector3:
	return Vector3((j - (COLS - 1) * 0.5) * (WIDE - 0.10) / COLS, y - 0.004, 0.052)

func refresh() -> void:
	var list := KeepRoll.sessions().slice(0, COLS * 4)
	var says := list.map(func(s: Dictionary) -> Array: return [s["id"], KeepRoll.label_of(s), Looks.accent_of(s)])
	if says == _said:
		return
	_said = says
	for n: Node3D in _keys.values():
		n.queue_free()
	_keys.clear()
	for i in list.size():
		var n := _key(list[i], i)
		var row := int(i / float(COLS)) * (2 if list.size() <= FEW else 1)
		n.position = _hook(i % COLS, HIGH * 0.5 - 0.09 - row * 0.27)
		n.scale = Vector3.ONE * (1.22 if list.size() <= FEW else 1.0)
		add_child(n)
		_keys[list[i]["id"]] = n

## Somebody was at this key.
func swing(session: String) -> void:
	if _keys.has(session) and not Settings.calm:
		var t := create_tween()
		for a: float in [0.35, -0.24, 0.14, -0.07, 0.0]:
			t.tween_property(_keys[session], "rotation:z", a, 0.28).set_trans(Tween.TRANS_SINE)

func _key(session: Dictionary, i: int) -> Node3D:
	var k := MeshKit.new()
	var metal := StationKit.surface(["brass", "steel", "iron"][Palette.hash_of(str(session["id"])) % 3])
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.012, 0)))
	k.torus(metal, 0.013, 0.0016, 14, 5)
	k.pop()
	k.push(Transform3D(Basis(Vector3.BACK, 0.12 * (1.0 if i % 2 else -1.0)), Vector3(0, -0.024, 0)))
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.018, 0)))
	k.torus(metal, 0.016, 0.0036, 16, 6)
	k.pop()
	k.cylinder(metal, Vector3(0, -0.120, 0), 0.0042, 0.088, 8)
	k.cylinder(metal, Vector3(0, -0.046, 0), 0.0075, 0.010, 10, 0.002)
	for t in 2 + i % 2:
		k.box(metal, Vector3(0.012, -0.112 + t * 0.013, 0), Vector3(0.020 - 0.004 * (t % 2), 0.007, 0.005), 0.001)
	k.pop()
	# The tag: enamel in the colour of the session, with its name.
	var c := Looks.accent_of(session)
	k.box(Mats.plain(c.darkened(0.25), 0.3), Vector3(0, -0.170, 0.006), Vector3(0.150, 0.046, 0.005), 0.002)
	k.tube(metal, PackedVector3Array([Vector3(0.0, -0.028, 0.002), Vector3(0.003, -0.10, 0.009), Vector3(0.0, -0.148, 0.006)]), 0.0011, 5, 0.0)
	var n := k.instance("Key")
	var l := KeepSigns.label(KeepRoll.label_of(session).to_upper(), "sign", 0.030, Color.WHITE if c.get_luminance() < 0.6 else Color("#120C08"), true, 0.135)
	l.position = Vector3(0, -0.170, 0.0095)
	n.add_child(l)
	n.visibility_range_end = 12.0
	return n
